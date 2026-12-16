require "bigdecimal"

module Routing
  class Engine
    class InvalidInput < StandardError; end
    class InvalidProposal < StandardError; end

    def initialize(depot:, orders:, vehicles:)
      raise InvalidInput, "O depósito precisa de coordenadas confirmadas." unless depot[:ready]
      raise InvalidInput, "Selecione ao menos um pedido." if orders.empty?
      raise InvalidInput, "Selecione veículos ativos." if vehicles.empty? || vehicles.any? { |vehicle| !vehicle[:active] }

      @depot = depot
      @orders = orders.index_by { |order| order.fetch(:id) }
      @vehicles = vehicles.index_by { |vehicle| vehicle.fetch(:id) }
    end

    def locations
      @locations ||= [@depot, *@orders.values.map { |order| order.fetch(:address) }.select { |address| address[:ready] }]
        .uniq { |address| address.fetch(:id) }
    end

    def demands(matrix, max_shipments:)
      pending = []
      shipment_count = 0
      shipments = @orders.values.flat_map do |order|
        address = order.fetch(:address)
        items = order.fetch(:items)
        if !address[:ready]
          pending.concat(items.map { |item| remainder(order, item, "ADDRESS_NOT_GEOCODED") })
          next []
        end
        if address.fetch(:id) != depot_id && (!matrix[[depot_id, address.fetch(:id)]] || !matrix[[address.fetch(:id), depot_id]])
          pending.concat(items.map { |item| remainder(order, item, "ROUTE_NOT_FOUND") })
          next []
        end

        invalid, valid = items.partition { |item| !valid_item?(item) }
        if invalid.any?
          pending.concat(items.map { |item| remainder(order, item, "INVALID_PACKAGE_DATA") })
          next []
        end

        whole = shipment(order, valid.map { |item| allocation(item, item.fetch(:package_quantity)) })
        if @vehicles.values.any? { |vehicle| fits?(vehicle, whole.fetch(:weight_kg), whole.fetch(:volume_m3)) }
          shipment_count += 1
          check_shipment_limit(shipment_count, max_shipments)
          next [whole]
        end

        valid.flat_map do |item|
          unit = shipment(order, [allocation(item, 1)])
          if @vehicles.values.none? { |vehicle| fits?(vehicle, unit.fetch(:weight_kg), unit.fetch(:volume_m3)) }
            pending << remainder(order, item, "PACKAGE_EXCEEDS_VEHICLE_CAPACITY")
            next []
          end

          quantity = item.fetch(:package_quantity)
          shipment_count += quantity
          check_shipment_limit(shipment_count, max_shipments)
          Array.new(quantity) { unit }
        end
      end
      [shipments, pending]
    end

    # Each proposal route references shipment indices in visit order.
    def evaluate(matrix:, shipments:, pending:, proposal:)
      used_vehicles = {}
      used_shipments = {}
      routes = proposal.filter_map do |route|
        vehicle_id = route.fetch(:vehicle_id)
        vehicle = @vehicles[vehicle_id]
        raise InvalidProposal, "Veículo inválido ou repetido." if !vehicle || used_vehicles[vehicle_id]

        used_vehicles[vehicle_id] = true
        visits = route.fetch(:shipments).map do |index|
          unless index.is_a?(Integer) && index.between?(0, shipments.size - 1) && !used_shipments[index]
            raise InvalidProposal, "Demanda desconhecida ou repetida."
          end
          used_shipments[index] = true
          shipments.fetch(index)
        end
        next if visits.empty?

        build_route(vehicle_id, vehicle, visits, matrix)
      end
      unallocated = pending + shipments.each_with_index.flat_map do |demand, index|
        next [] if used_shipments[index]

        demand.fetch(:items).map do |item|
          { order_id: demand.fetch(:order_id), order_item_id: item.fetch(:order_item_id),
            package_quantity: item.fetch(:package_quantity), reason_code: "NOT_ASSIGNED_BY_SOLVER" }
        end
      end
      unallocated = unallocated.group_by { |item| item.values_at(:order_id, :order_item_id, :reason_code) }.values.map do |items|
        items.first.merge(package_quantity: items.sum { |item| item.fetch(:package_quantity) })
      end
      {
        status: routes.empty? ? "infeasible" : (unallocated.empty? ? "complete" : "partial"),
        routes: routes, unallocated_orders: unallocated, vehicles_used: routes.size,
        total_cost: routes.sum { |route| route.fetch(:estimated_cost) },
        total_distance_km: routes.sum { |route| route.fetch(:total_distance_km) },
        total_travel_time_min: routes.sum { |route| route.fetch(:estimated_travel_time_min) }
      }
    end

    private

    def check_shipment_limit(count, limit)
      raise InvalidInput, "A seleção excede o limite de #{limit} demandas de otimização." if count > limit
    end

    def depot_id = @depot.fetch(:id)
    def decimal(value) = BigDecimal(value.to_s)

    def valid_item?(item)
      quantity = item.fetch(:package_quantity)
      quantity.is_a?(Integer) && quantity.positive? &&
        decimal(item.fetch(:weight_kg)).positive? && decimal(item.fetch(:volume_m3)).positive?
    rescue ArgumentError
      false
    end

    def allocation(item, quantity)
      { order_item_id: item.fetch(:id), package_quantity: quantity,
        product_package_id: item.fetch(:product_package_id), package_name: item.fetch(:package_name),
        weight_kg: decimal(item.fetch(:weight_kg)) * quantity, volume_m3: decimal(item.fetch(:volume_m3)) * quantity }
    end

    def remainder(order, item, reason)
      { order_id: order.fetch(:id), order_item_id: item.fetch(:id),
        package_quantity: item.fetch(:package_quantity), reason_code: reason }
    end

    def shipment(order, items)
      { order_id: order.fetch(:id), address_id: order.fetch(:address).fetch(:id), items: items,
        weight_kg: items.sum { |item| item.fetch(:weight_kg) }, volume_m3: items.sum { |item| item.fetch(:volume_m3) } }
    end

    def fits?(vehicle, weight, volume)
      weight <= decimal(vehicle.fetch(:max_payload_kg)) && volume <= decimal(vehicle.fetch(:max_volume_m3))
    end

    def build_route(vehicle_id, vehicle, visits, matrix)
      weight = visits.sum { |visit| visit.fetch(:weight_kg) }
      volume = visits.sum { |visit| visit.fetch(:volume_m3) }
      raise InvalidProposal, "A rota excede a capacidade do veículo." unless fits?(vehicle, weight, volume)

      previous = depot_id
      metres = 0
      seconds = 0
      stops = visits.group_by { |visit| visit.fetch(:address_id) }.map.with_index(1) do |(address_id, address_visits), sequence|
        leg = road_leg(matrix, previous, address_id)
        previous = address_id
        metres += leg.fetch(:distance_m)
        seconds += leg.fetch(:duration_s)
        orders = address_visits.group_by { |visit| visit.fetch(:order_id) }.map do |order_id, order_visits|
          items = order_visits.flat_map { |visit| visit.fetch(:items) }.group_by { |item| item.fetch(:order_item_id) }
          packages = items.values.map do |allocations|
            allocations.first.slice(:order_item_id, :product_package_id, :package_name).merge(
              package_quantity: allocations.sum { |item| item.fetch(:package_quantity) }
            )
          end
          { order_id: order_id, packages: packages }
        end
        { sequence: sequence, address_id: address_id, orders: orders,
          distance_from_previous_km: decimal(leg.fetch(:distance_m)) / 1000,
          travel_time_from_previous_min: decimal(leg.fetch(:duration_s)) / 60 }
      end
      return_leg = road_leg(matrix, previous, depot_id)
      distance = decimal(metres + return_leg.fetch(:distance_m)) / 1000
      {
        vehicle_id: vehicle_id, stops: stops, total_weight_kg: weight, total_volume_m3: volume,
        weight_occupancy_pct: weight / decimal(vehicle.fetch(:max_payload_kg)) * 100,
        volume_occupancy_pct: volume / decimal(vehicle.fetch(:max_volume_m3)) * 100,
        total_distance_km: distance, estimated_cost: distance * decimal(vehicle.fetch(:cost_per_km)),
        estimated_travel_time_min: decimal(seconds + return_leg.fetch(:duration_s)) / 60
      }
    end

    def road_leg(matrix, origin, destination)
      return { distance_m: 0, duration_s: 0 } if origin == destination

      matrix.fetch([origin, destination]) { raise InvalidProposal, "A rota consolidada contém um trecho rodoviário indisponível." }
    end
  end
end
