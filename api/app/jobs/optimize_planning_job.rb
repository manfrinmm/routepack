class OptimizePlanningJob < ApplicationJob
  MAX_SHIPMENTS = 1_000
  MAX_LOCATIONS = 100

  def perform(version_id, manual_routes = nil)
    version = PlanningVersion.find(version_id)
    version.with_lock do
      return unless version.processing?

      begin
        result = Timeout.timeout(limits.total_timeout_s) { optimize(version, manual_routes) }
        version.update!(status: result.fetch(:status), result: result)
      rescue Routing::Engine::InvalidInput, Routing::ProviderError, Routing::Engine::InvalidProposal, Timeout::Error => error
        message = error.is_a?(Timeout::Error) ? "O tempo limite de roteirização foi atingido." : error.message
        Rails.logger.warn("PlanningVersion #{version.id}: #{message}")
        version.update!(status: :failed, error: message)
      end
    end
  end

  private

  def optimize(version, manual_routes)
    snapshot = version.snapshot.deep_symbolize_keys
    depot, vehicles = snapshot.values_at(:depot, :vehicles)
    engine = Routing::Engine.new(**snapshot)
    if engine.locations.length > MAX_LOCATIONS
      raise Routing::Engine::InvalidInput, "A seleção excede o limite de #{MAX_LOCATIONS} locais."
    end

    if engine.locations.length > 1
      provider = Routing::RoutingProvider.new(http: Routing::GoogleHttp.new(timeout: 12))
      matrix = provider.matrix(engine.locations)
    else
      matrix = {}
    end
    shipments, pending = engine.demands(matrix, max_shipments: MAX_SHIPMENTS)
    if manual_routes
      proposal = Routing::ManualPlan.new(shipments).proposal(manual_routes.map(&:deep_symbolize_keys))
      result = engine.evaluate(matrix: matrix, shipments: shipments, pending: pending, proposal: proposal)
      return attach_geometry(result, engine, provider)
    end
    if shipments.empty?
      return engine.evaluate(matrix: matrix, shipments: shipments, pending: pending, proposal: [])
    end

    solver = Routing::RouteSolver.new(http: Routing::GoogleHttp.new(timeout: limits.solver_timeout_s + 5))
    candidates = []
    grouped = group_indices(shipments, vehicles)
    individual = shipments.each_index.map { |index| [index] }
    scenarios = [[individual, false], [individual, true]]
    scenarios << [grouped, false] if grouped != individual && grouped.any? { |indices| indices.size > 1 }
    scenarios.each do |groups, allow_partial|
      next if allow_partial && candidates.any? { |result| result.fetch(:unallocated_orders) == pending }
      break if version.planning_attempts.size >= limits.max_attempts

      attempt = version.planning_attempts.create!(solver: "google-route-optimization/v1", status: "processing",
        parameters: { allow_partial: allow_partial, grouped_by_address: groups == grouped && groups != individual, timeout_s: limits.solver_timeout_s })
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        model = groups.map { |indices| merge_demands(shipments.values_at(*indices)) }
        solution = solver.solve(depot_id: depot.fetch(:id), matrix: matrix, vehicles: vehicles, shipments: model,
          allow_partial: allow_partial, timeout: limits.solver_timeout_s)
        proposal = solution.map do |route|
          indices = route.fetch(:shipments).flat_map do |index|
            unless index.is_a?(Integer) && index.between?(0, groups.size - 1)
              raise Routing::Engine::InvalidProposal, "O otimizador identificou uma demanda desconhecida."
            end
            groups.fetch(index)
          end
          route.merge(shipments: indices)
        end
        result = engine.evaluate(matrix: matrix, shipments: shipments, pending: pending, proposal: proposal)
        candidates << result
        attempt.update!(status: result.fetch(:status), duration_ms: elapsed_ms(started))
      rescue Routing::ProviderError, Routing::Engine::InvalidProposal => error
        attempt.update!(status: "failed", error: error.message, duration_ms: elapsed_ms(started))
      rescue Timeout::Error
        attempt.update!(status: "failed", error: "Tempo limite atingido.", duration_ms: elapsed_ms(started))
        raise
      end
    end
    raise Routing::ProviderError, "Nenhuma tentativa retornou um resultado válido." if candidates.empty?

    attach_geometry(candidates.reduce { |current, other| prefer(current, other) }, engine, provider)
  rescue Timeout::Error
    raise if candidates.blank?

    best = candidates.reduce { |current, other| prefer(current, other) }
    best.fetch(:routes).each do |route|
      route[:geometry_error] ||= "Tempo limite atingido antes de obter o traçado." unless route.key?(:encoded_polylines)
    end
    best
  end

  def group_indices(shipments, vehicles)
    shipments.each_index.group_by { |index| shipments.fetch(index).fetch(:address_id) }.values.flat_map do |indices|
      demand = merge_demands(shipments.values_at(*indices))
      if vehicles.any? { |vehicle| BigDecimal(vehicle.fetch(:max_payload_kg).to_s) >= demand.fetch(:weight_kg) &&
          BigDecimal(vehicle.fetch(:max_volume_m3).to_s) >= demand.fetch(:volume_m3) }
        [indices]
      else
        indices.map { |index| [index] }
      end
    end
  end

  def merge_demands(shipments)
    shipments.first.merge(weight_kg: shipments.sum { |shipment| shipment.fetch(:weight_kg) },
      volume_m3: shipments.sum { |shipment| shipment.fetch(:volume_m3) })
  end

  def attach_geometry(result, engine, provider)
    depot = engine.locations.first
    locations = engine.locations.index_by { |location| location.fetch(:id) }
    result.fetch(:routes).each do |route|
      stops = route.fetch(:stops).map { |stop| locations.fetch(stop.fetch(:address_id)) }
      begin
        route[:encoded_polylines] = provider ? provider.polylines([depot, *stops, depot]) : []
      rescue Routing::ProviderError => error
        Rails.logger.warn("PlanningVersion #{version.id}: #{error.message}")
        route[:geometry_error] = error.message
      end
    end
    result
  end

  def prefer(current, other)
    priority = { "complete" => 0, "partial" => 1, "infeasible" => 2 }
    return priority.fetch(other[:status]) < priority.fetch(current[:status]) ? other : current if other[:status] != current[:status]
    return current unless current[:unallocated_orders] == other[:unallocated_orders]

    fields = %i[total_cost vehicles_used total_distance_km]
    current_key = current.values_at(*fields) + [current.fetch(:routes).sum { |route| route.fetch(:stops).size }]
    other_key = other.values_at(*fields) + [other.fetch(:routes).sum { |route| route.fetch(:stops).size }]
    (other_key <=> current_key).negative? ? other : current
  end

  def elapsed_ms(started)
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000).round
  end

  def limits = Rails.configuration.x.routing
end
