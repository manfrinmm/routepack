module Routing
  class ManualPlan
    def initialize(shipments)
      @shipments = shipments
    end

    def proposal(routes)
      available = Hash.new { |hash, key| hash[key] = [] }
      @shipments.each_with_index do |shipment, index|
        shipment.fetch(:items).each { |item| available[item.fetch(:order_item_id)] << index }
      end
      routes.map do |route|
        addresses = {}
        visits = route.fetch(:stops).flat_map do |stop|
          address = stop.fetch(:address_id)
          if addresses[address] || stop.fetch(:packages).empty?
            raise Engine::InvalidProposal, "Informe uma única parada, com embalagens, para cada endereço da rota."
          end
          addresses[address] = true
          quantities = stop.fetch(:packages).each_with_object({}) do |item, result|
            id, count = item.values_at(:order_item_id, :package_quantity)
            unless count.is_a?(Integer) && count.positive? && !result.key?(id)
              raise Engine::InvalidProposal, "Informe uma quantidade inteira e positiva por item."
            end
            result[id] = count
          end
          allocate(available, quantities, address)
        end
        { vehicle_id: route.fetch(:vehicle_id), shipments: visits }
      end
    end

    private

    def allocate(available, quantities, address)
      visits = []
      until quantities.empty?
        index = available[quantities.keys.first].first
        demand = index && @shipments[index]
        unless demand && demand.fetch(:address_id) == address && demand.fetch(:items).all? { |item|
          quantities.fetch(item.fetch(:order_item_id), 0) >= item.fetch(:package_quantity)
        }
          raise Engine::InvalidProposal, "A parada contém item incompatível, pedido indivisível fracionado ou quantidade excedente."
        end

        demand.fetch(:items).each do |item|
          id = item.fetch(:order_item_id)
          quantities[id] -= item.fetch(:package_quantity)
          quantities.delete(id) if quantities[id].zero?
          available[id].shift
        end
        visits << index
      end
      visits
    end
  end
end
