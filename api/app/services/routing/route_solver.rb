module Routing
  class RouteSolver
    SCOPE = "https://www.googleapis.com/auth/cloud-platform"
    LOAD_SCALES = { weight_kg: 1_000, volume_m3: 1_000_000_000 }.freeze

    def initialize(http:, project: ENV["GOOGLE_CLOUD_PROJECT"], credentials: nil)
      @http = http
      @project = project.presence || raise(ProviderError, "O projeto da Route Optimization API não foi configurado.")
      unless @project.match?(/\A[a-z0-9][a-z0-9-]*\z/)
        raise ProviderError, "Identificador do projeto Google inválido."
      end
      @credentials = credentials
    end

    def solve(depot_id:, matrix:, vehicles:, shipments:, allow_partial:, timeout:)
      ids = [depot_id, *shipments.map { |shipment| shipment.fetch(:address_id) }].uniq
      tags = ids.map { |id| "address-#{id}" }
      rows = ids.map do |origin|
        legs = ids.map do |destination|
          next { distance_m: 0, duration_s: 0 } if origin == destination

          matrix.fetch([origin, destination]) do
            raise ProviderError, "A Route Optimization API requer uma matriz completa entre os destinos elegíveis."
          end
        end
        { meters: legs.map { |leg| leg.fetch(:distance_m) },
          durations: legs.map { |leg| "#{BigDecimal(leg.fetch(:duration_s).to_s).to_s("F")}s" } }
      end
      max_metres = rows.flat_map { |row| row.fetch(:meters) }.max
      max_cost = vehicles.map { |vehicle| BigDecimal(vehicle.fetch(:cost_per_km).to_s) }.max
      penalty = ((shipments.length + vehicles.length) * max_metres * max_cost / 1000 + 1).to_f
      body = {
        timeout: "#{timeout}s", considerRoadTraffic: false, useGeodesicDistances: false,
        model: {
          durationDistanceMatrixSrcTags: tags, durationDistanceMatrixDstTags: tags,
          durationDistanceMatrices: [{ rows: rows }],
          vehicles: vehicles.map { |vehicle| google_vehicle(vehicle, tags.first) },
          shipments: shipments.map { |shipment| google_shipment(shipment, allow_partial ? penalty : nil) }
        }
      }
      data = @http.post("https://routeoptimization.googleapis.com/v1/projects/#{@project}:optimizeTours",
        headers: { "Authorization" => "Bearer #{access_token}", "x-goog-user-project" => @project }, body: body)
      if data["validationErrors"].present?
        raise ProviderError, "A Route Optimization API rejeitou o modelo enviado."
      end
      routes = data.fetch("routes", [])
      if routes.empty? && data.fetch("skippedShipments", []).empty?
        raise ProviderError, "A Route Optimization API não retornou rotas nem demandas ignoradas."
      end

      routes.filter_map do |route|
        visits = route.fetch("visits", [])
        next if visits.empty?

        vehicle_index = route.fetch("vehicleIndex", 0)
        unless vehicle_index.is_a?(Integer) && vehicle_index.between?(0, vehicles.size - 1)
          raise ProviderError, "O otimizador identificou um veículo desconhecido."
        end
        { vehicle_id: vehicles.fetch(vehicle_index).fetch(:id), shipments: visits.map { |visit| visit.fetch("shipmentIndex", 0) } }
      end
    rescue KeyError, TypeError, NoMethodError
      raise ProviderError, "Resposta inválida da Route Optimization API."
    end

    private

    def access_token
      @credentials ||= Google::Auth.get_application_default([SCOPE])
      @credentials.fetch_access_token!.fetch("access_token")
    rescue Signet::AuthorizationError, Google::Auth::Error, ArgumentError, KeyError
      raise ProviderError, "Não foi possível autenticar a Route Optimization API."
    end

    def google_vehicle(vehicle, depot_tag)
      capacities = { weight_kg: :max_payload_kg, volume_m3: :max_volume_m3 }
      {
        startTags: [depot_tag], endTags: [depot_tag], costPerKilometer: BigDecimal(vehicle.fetch(:cost_per_km).to_s).to_f,
        loadLimits: LOAD_SCALES.to_h do |field, scale|
          [field, { maxLoad: scale_load(vehicle.fetch(capacities.fetch(field)), scale, :floor) }]
        end
      }
    end

    def google_shipment(shipment, penalty)
      data = {
        deliveries: [{ tags: ["address-#{shipment.fetch(:address_id)}"], duration: "0s" }],
        loadDemands: LOAD_SCALES.to_h do |field, scale|
          [field, { amount: scale_load(shipment.fetch(field), scale, :ceil) }]
        end
      }
      data[:penaltyCost] = penalty if penalty
      data
    end

    def scale_load(value, scale, rounding)
      result = (BigDecimal(value.to_s) * scale).public_send(rounding)
      raise ProviderError, "A capacidade não pode ser representada no otimizador." unless result.between?(0, (2**63) - 1)

      result.to_s
    end
  end
end
