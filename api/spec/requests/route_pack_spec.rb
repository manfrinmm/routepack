require "rails_helper"

RSpec.describe "Fluxo do RoutePack", type: :request do
  include ActiveJob::TestHelper

  let(:organization) { Organization.create!(name: "Empresa teste") }
  let(:user) { User.create!(name: "Operador", email: "operador@example.test", password: "senha-local-teste") }

  def body = JSON.parse(response.body)

  def sign_in(role)
    Membership.create!(organization: organization, user: user, role: role)
    get "/api/v1/auth/csrf"
    post "/api/v1/auth/login", params: { auth: { email: user.email, password: user.password } },
      headers: { "X-CSRF-Token" => body.fetch("csrf_token") }, as: :json
    expect(response).to have_http_status(:ok)
    @csrf = { "X-CSRF-Token" => body.fetch("csrf_token") }
  end

  def address_for(company, number: "1")
    company.addresses.create!(street: "Rua A", number: number, city: "Cidade", state: "SP", zip_code: "00000-000",
      coordinates: { latitude: -23, longitude: -46 })
  end

  it "impede usar endereço de outra empresa e restringe frota por papel" do
    sign_in("planner")
    other = address_for(Organization.create!(name: "Outra empresa"))
    get "/api/v1/addresses/#{other.id}"
    expect(response).to have_http_status(:not_found)

    post "/api/v1/vehicles", params: { vehicle: { plate: "ABC1234" } }, headers: @csrf, as: :json
    expect(response).to have_http_status(:forbidden)
    post "/api/v1/products", params: { product: { name: "Item", sku: "P" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "preserva o snapshot, processa via adaptadores e só aprova parcial com confirmação" do
    sign_in("administrator")
    depot = address_for(organization)
    destination = address_for(organization, number: "2")
    put "/api/v1/organization/depot", params: { address_id: depot.id }, headers: @csrf, as: :json
    expect(response).to have_http_status(:ok)
    product = organization.products.create!(name: "Produto", sku: "P")
    package = product.product_packages.create!(name: "Caixa", units_per_package: 6, weight_kg: 100, length_m: 1, width_m: 1, height_m: 1)
    post "/api/v1/orders", params: { order: { address_id: destination.id, order_number: "P1",
      items: [{ product_package_id: package.id, package_quantity: 3 }] } }, headers: @csrf, as: :json
    expect(response).to have_http_status(:created)
    order_id = body.fetch("id")
    vehicle = organization.vehicles.create!(plate: "ABC1234", type: "Van", max_payload_kg: 200,
      internal_length_m: 2, internal_width_m: 2, internal_height_m: 2, cost_per_km: 4)
    post "/api/v1/plannings", params: { planning: { name: "Plano", planning_date: "2026-12-15" } }, headers: @csrf, as: :json
    expect(response).to have_http_status(:created)
    planning_id = body.fetch("id")
    post "/api/v1/plannings/#{planning_id}/orders", params: { order_id: order_id }, headers: @csrf, as: :json
    expect(response).to have_http_status(:ok)
    post "/api/v1/plannings/#{planning_id}/vehicles", params: { vehicle_id: vehicle.id }, headers: @csrf, as: :json
    expect(response).to have_http_status(:ok)

    post "/api/v1/plannings/#{planning_id}/optimize", headers: @csrf, as: :json
    expect(response).to have_http_status(:accepted)
    version_id = body.fetch("id")
    package.update!(weight_kg: 500)
    matrix = {
      [depot.id, destination.id] => { distance_m: 10_000, duration_s: 720 },
      [destination.id, depot.id] => { distance_m: 15_000, duration_s: 900 }
    }
    provider = instance_double(Routing::RoutingProvider, matrix: matrix, polylines: ["encoded"])
    solver = instance_double(Routing::RouteSolver)
    allow(Routing::RoutingProvider).to receive(:new).and_return(provider)
    allow(Routing::RouteSolver).to receive(:new).and_return(solver)
    allow(solver).to receive(:solve).with(hash_including(allow_partial: false)).and_return([])
    allow(solver).to receive(:solve).with(hash_including(allow_partial: true)).and_return([{ vehicle_id: vehicle.id, shipments: [0, 1] }])
    perform_enqueued_jobs

    get "/api/v1/planning-versions/#{version_id}"
    expect(body.fetch("status")).to eq("partial")
    expect(BigDecimal(body.dig("result", "total_cost").to_s)).to eq(100)
    expect(body.dig("result", "unallocated_orders", 0, "package_quantity")).to eq(1)

    item_id = body.dig("snapshot", "orders", 0, "items", 0, "id")
    post "/api/v1/planning-versions/#{version_id}/adjustments", params: {
      routes: [{ vehicle_id: vehicle.id, stops: [{ address_id: destination.id,
        packages: [{ order_item_id: item_id, package_quantity: 1 }] }] }]
    }, headers: @csrf, as: :json
    expect(response).to have_http_status(:accepted)
    adjusted_id = body.fetch("id")
    perform_enqueued_jobs
    get "/api/v1/planning-versions/#{adjusted_id}"
    expect(body).to include("number" => 2, "source" => "manual", "status" => "partial")
    expect(body.dig("result", "unallocated_orders", 0, "package_quantity")).to eq(2)
    expect(PlanningVersion.find(version_id).result.dig("unallocated_orders", 0, "package_quantity")).to eq(1)

    post "/api/v1/planning-versions/#{version_id}/approve", headers: @csrf, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    post "/api/v1/planning-versions/#{version_id}/approve", params: { confirm_partial: true }, headers: @csrf, as: :json
    expect(response).to have_http_status(:ok)
    expect(body.fetch("status")).to eq("partial")
    post "/api/v1/planning-versions/#{version_id}/export", headers: @csrf, as: :json
    expect(response).to have_http_status(:accepted)
    perform_enqueued_jobs
    get "/api/v1/planning-versions/#{version_id}/export"
    expect(response).to have_http_status(:ok)
    expect(CSV.parse(response.body).last).to eq([vehicle.id, 1, destination.id, order_id, package.id, 2].map(&:to_s))
  end
end
