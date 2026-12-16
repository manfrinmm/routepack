require "rails_helper"

RSpec.describe Routing::Engine do
  let(:depot) { { id: 1, ready: true } }
  let(:matrix) do
    [[1, 2, 12_000], [2, 3, 8_000], [3, 1, 10_000], [2, 1, 10_000], [1, 3, 12_000]]
      .to_h { |origin, destination, metres| [[origin, destination], { distance_m: metres, duration_s: metres / 10 }] }
  end

  def order(id, address_id:, count: 1, ready: true, weight: 100, volume: "0.25")
    { id: id, address: { id: address_id, ready: ready },
      items: [{ id: id + 100, product_package_id: 1, package_name: "Caixa", package_quantity: count,
        weight_kg: weight, volume_m3: volume }] }
  end

  def vehicle(id, weight: 600, volume: 2)
    { id: id, active: true, max_payload_kg: weight, max_volume_m3: volume, cost_per_km: "3.85" }
  end

  it "consolida o endereço e usa os trechos consolidados, incluindo o retorno" do
    engine = described_class.new(depot: depot, vehicles: [vehicle(4)],
      orders: [order(1, address_id: 2), order(2, address_id: 3), order(3, address_id: 2)])
    shipments, pending = engine.demands(matrix, max_shipments: 10)
    result = engine.evaluate(matrix: matrix, shipments: shipments, pending: pending,
      proposal: [{ vehicle_id: 4, shipments: [0, 1, 2] }])

    expect(result).to include(status: "complete", total_distance_km: 30,
      total_cost: BigDecimal("115.50"), total_travel_time_min: 50, unallocated_orders: [])
    route = result.fetch(:routes).first
    expect(route).to include(total_weight_kg: 300, total_volume_m3: BigDecimal("0.75"), weight_occupancy_pct: 50)
    expect(route.fetch(:stops).map { |stop| [stop[:address_id], stop[:orders].pluck(:order_id)] })
      .to eq([[2, [1, 3]], [3, [2]]])
  end

  it "divide em embalagens inteiras apenas quando nenhum candidato comporta o pedido" do
    orders = [order(1, address_id: 2, count: 10)]
    vehicles = [vehicle(4), vehicle(5)]
    engine = described_class.new(depot: depot, vehicles: vehicles, orders: orders)
    shipments, pending = engine.demands(matrix, max_shipments: 10)
    result = engine.evaluate(matrix: matrix, shipments: shipments, pending: pending,
      proposal: [{ vehicle_id: 4, shipments: (0..5).to_a }, { vehicle_id: 5, shipments: (6..9).to_a }])
    expect(result.fetch(:status)).to eq("complete")
    expect(result.fetch(:routes).map { |route| route.dig(:stops, 0, :orders, 0, :packages, 0, :package_quantity) }).to eq([6, 4])

    indivisible = described_class.new(depot: depot, vehicles: [*vehicles, vehicle(6, weight: 1_000, volume: "2.5")], orders: orders)
    whole, remaining = indivisible.demands(matrix, max_shipments: 10)
    expect(whole.map { |shipment| shipment.dig(:items, 0, :package_quantity) }).to eq([10])
    expect(remaining).to be_empty
  end

  it "não aceita excesso de volume nem duplicação de embalagens" do
    engine = described_class.new(depot: depot, vehicles: [vehicle(4, volume: "0.5"), vehicle(5)],
      orders: [order(1, address_id: 2, count: 3)])
    shipments, pending = engine.demands(matrix, max_shipments: 10)
    [ [{ vehicle_id: 4, shipments: [0] }], [{ vehicle_id: 5, shipments: [0, 0] }] ].each do |proposal|
      expect { engine.evaluate(matrix: matrix, shipments: shipments, pending: pending, proposal: proposal) }
        .to raise_error(Routing::Engine::InvalidProposal)
    end
  end

  it "diferencia destino pendente de demanda ignorada pelo solver em plano parcial" do
    orders = [order(1, address_id: 2), order(2, address_id: 3), order(3, address_id: 7, ready: false)]
    engine = described_class.new(depot: depot, vehicles: [vehicle(4)], orders: orders)
    shipments, pending = engine.demands(matrix, max_shipments: 10)
    result = engine.evaluate(matrix: matrix, shipments: shipments, pending: pending, proposal: [{ vehicle_id: 4, shipments: [0] }])
    expect(result.fetch(:status)).to eq("partial")
    expect(result.fetch(:unallocated_orders).map { |row| [row[:order_id], row[:package_quantity], row[:reason_code]] })
      .to eq([[3, 1, "ADDRESS_NOT_GEOCODED"], [2, 1, "NOT_ASSIGNED_BY_SOLVER"]])
  end
end
