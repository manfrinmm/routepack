development = Rails.env.development?

organization_name = ENV.fetch("ROUTEPACK_ORGANIZATION") { development ? "RoutePack Demo" : raise("Configure ROUTEPACK_ORGANIZATION") }
admin_email = ENV.fetch("ROUTEPACK_ADMIN_EMAIL") { development ? "admin@routepack.local" : raise("Configure ROUTEPACK_ADMIN_EMAIL") }
admin_password = ENV.fetch("ROUTEPACK_ADMIN_PASSWORD") { development ? "routepack123" : raise("Configure ROUTEPACK_ADMIN_PASSWORD") }

Organization.transaction do
  organization = Organization.find_or_create_by!(name: organization_name)
  user = User.find_or_create_by!(email: admin_email) do |new_user|
    new_user.name = "Administrador"
    new_user.password = admin_password
  end
  Membership.find_or_create_by!(organization: organization, user: user) { |membership| membership.role = :administrator }

  puts "Empresa #{organization.id} (#{organization.name}) com administrador #{user.email}."

  # Coordenadas aproximadas dos centros urbanos, já confirmadas para dispensar a geocodificação.
  addresses = {
    jatai: { street: "Rua Riachuelo", number: "100", district: "Centro", city: "Jataí", state: "GO",
             zip_code: "75800-000", latitude: -17.8814, longitude: -51.7144 },
    catalao: { street: "Avenida Vinte de Agosto", number: "200", district: "Centro", city: "Catalão", state: "GO",
               zip_code: "75701-000", latitude: -18.1656, longitude: -47.9440 },
    canarana: { street: "Avenida Mato Grosso", number: "300", district: "Centro", city: "Canarana", state: "MT",
                zip_code: "78640-000", latitude: -13.5515, longitude: -52.2705 },
    serranopolis: { street: "Avenida Goiás", number: "400", district: "Centro", city: "Serranópolis", state: "GO",
                    zip_code: "75820-000", latitude: -18.3067, longitude: -51.9586 }
  }.transform_values do |attributes|
    address = organization.addresses.find_or_initialize_by(attributes.slice(:street, :number, :city, :state))
    address.assign_attributes(attributes.slice(:district, :zip_code))
    address.coordinates = attributes.slice(:latitude, :longitude)
    address.save!
    address
  end

  package_specs = {
    big_bag: { name: "Big bag 1000 kg", units_per_package: 1000, weight_kg: 1000, length_m: 1.0, width_m: 1.0, height_m: 1.5 },
    bag: { name: "Saco 25 kg", units_per_package: 25, weight_kg: 25, length_m: 0.8, width_m: 0.5, height_m: 0.15 }
  }
  products = [
    ["BRA-MARANDU", "Semente Brachiaria brizantha cv. Marandu"],
    ["BRA-XARAES", "Semente Brachiaria brizantha cv. Xaraés"],
    ["BRA-PIATA", "Semente Brachiaria brizantha cv. Piatã"],
    ["BRA-PAIAGUAS", "Semente Brachiaria brizantha cv. Paiaguás"],
    ["BRA-BASILISK", "Semente Brachiaria decumbens cv. Basilisk"],
    ["BRA-HUMIDICOLA", "Semente Brachiaria humidicola"],
    ["BRA-RUZIZIENSIS", "Semente Brachiaria ruziziensis"],
    ["BRA-MAVUNO", "Semente Brachiaria híbrida Mavuno"],
    ["BRA-IPYPORA", "Semente Brachiaria híbrida BRS Ipyporã"],
    ["BRA-SABIA", "Semente Brachiaria híbrida Sabiá"]
  ].to_h do |sku, name|
    product = organization.products.find_or_create_by!(sku: sku) { |new_product| new_product.name = name }
    packages = package_specs.transform_values do |spec|
      package = product.product_packages.find_or_initialize_by(name: spec[:name])
      package.update!(spec)
      package
    end
    [sku, packages]
  end

  [
    { plate: "RPK1A00", type: "Truck", max_payload_kg: 14_000, internal_length_m: 8.5, internal_width_m: 2.45,
      internal_height_m: 2.6, cost_per_km: 6.5 },
    { plate: "RPK2B00", type: "Carreta", max_payload_kg: 32_000, internal_length_m: 14.0, internal_width_m: 2.48,
      internal_height_m: 2.7, cost_per_km: 9.8 }
  ].each do |attributes|
    organization.vehicles.find_or_initialize_by(plate: attributes[:plate]).update!(attributes.merge(active: true))
  end

  [
    ["PED-0001", :jatai, [["BRA-MARANDU", :big_bag, 4], ["BRA-XARAES", :bag, 40]]],
    ["PED-0002", :catalao, [["BRA-PIATA", :big_bag, 2], ["BRA-BASILISK", :bag, 60]]],
    ["PED-0003", :canarana, [["BRA-PAIAGUAS", :big_bag, 6], ["BRA-RUZIZIENSIS", :big_bag, 3]]],
    ["PED-0004", :serranopolis, [["BRA-HUMIDICOLA", :bag, 80], ["BRA-MAVUNO", :big_bag, 1]]],
    ["PED-0005", :jatai, [["BRA-IPYPORA", :bag, 30], ["BRA-SABIA", :big_bag, 2]]]
  ].each do |order_number, address_key, items|
    next if organization.orders.exists?(order_number: order_number)

    organization.orders.create!(
      order_number: order_number,
      address: addresses.fetch(address_key),
      items_attributes: items.map do |sku, package_key, quantity|
        { product_package: products.fetch(sku).fetch(package_key), package_quantity: quantity }
      end
    )
  end

  puts "#{organization.addresses.count} endereços, #{organization.products.count} produtos, " \
       "#{organization.vehicles.count} veículos e #{organization.orders.count} pedidos."
end
