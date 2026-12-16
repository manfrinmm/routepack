require "rails_helper"

RSpec.describe "Adaptadores do Google" do
  it "preserva direção, unidades e indisponibilidade dos trechos na matriz" do
    http = instance_double(Routing::GoogleHttp)
    entries = [
      { "condition" => "ROUTE_EXISTS" },
      { "destinationIndex" => 1, "condition" => "ROUTE_EXISTS", "distanceMeters" => 1_234, "duration" => "45.25s" },
      { "originIndex" => 1, "condition" => "ROUTE_NOT_FOUND" },
      { "originIndex" => 1, "destinationIndex" => 1, "condition" => "ROUTE_EXISTS" }
    ]
    expect(http).to receive(:post).with(Routing::RoutingProvider::MATRIX_URL,
      body: hash_including(travelMode: "DRIVE", routingPreference: "TRAFFIC_UNAWARE"),
      headers: hash_including("X-Goog-Api-Key" => "teste")).and_return(entries)
    locations = [{ id: 8, latitude: -23, longitude: -46 }, { id: 9, latitude: -23.1, longitude: -46.1 }]

    expect(Routing::RoutingProvider.new(http: http, api_key: "teste").matrix(locations))
      .to eq([8, 9] => { distance_m: 1_234, duration_s: BigDecimal("45.25") })
  end

  it "envia a matriz e capacidades sem embutir custo fixo ou de tempo" do
    credentials = double(fetch_access_token!: { "access_token" => "teste" })
    http = instance_double(Routing::GoogleHttp)
    expect(http).to receive(:post) do |url, body:, headers:|
      expect(url).to end_with("/projects/routepack-teste:optimizeTours")
      expect(headers).to include("Authorization" => "Bearer teste")
      expect(body).to include(considerRoadTraffic: false, useGeodesicDistances: false)
      model = body.fetch(:model)
      expect(model.fetch(:durationDistanceMatrixSrcTags)).to eq(%w[address-8 address-9])
      expect(model.dig(:durationDistanceMatrices, 0, :rows).map { |row| row.fetch(:meters) }).to eq([[0, 1_234], [5_678, 0]])
      vehicle = model.fetch(:vehicles).first
      expect(vehicle).to include(costPerKilometer: 3.85)
      expect(vehicle.keys & %i[costPerHour costPerTraveledHour fixedCost]).to be_empty
      expect(vehicle.dig(:loadLimits, :weight_kg, :maxLoad)).to eq("600000")
      expect(model.dig(:shipments, 0)).not_to have_key(:penaltyCost)
      { "routes" => [{ "visits" => [{}] }] }
    end
    matrix = {
      [8, 9] => { distance_m: 1_234, duration_s: 30 },
      [9, 8] => { distance_m: 5_678, duration_s: 50 }
    }
    result = Routing::RouteSolver.new(http: http, project: "routepack-teste", credentials: credentials).solve(
      depot_id: 8, matrix: matrix, allow_partial: false, timeout: 10,
      vehicles: [{ id: 4, max_payload_kg: 600, max_volume_m3: 2, cost_per_km: "3.85" }],
      shipments: [{ address_id: 9, weight_kg: 100, volume_m3: BigDecimal("0.25") }]
    )
    expect(result).to eq([{ vehicle_id: 4, shipments: [0] }])
  end
end
