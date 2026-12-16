class CatalogController < ApplicationController
  RESOURCES = {
    "addresses" => [:address, AddressRegistration::PARAMS],
    "products" => [:product, %i[name sku]],
    "product_packages" => [:product_package, %i[name units_per_package weight_kg length_m width_m height_m]],
    "orders" => [:order, [:address_id, :order_number, {
      address: AddressRegistration::PARAMS, items: [%i[id product_package_id package_quantity total_weight_kg _destroy]]
    }]],
    "vehicles" => [:vehicle, %i[plate type max_payload_kg internal_length_m internal_width_m internal_height_m cost_per_km active]]
  }.freeze

  def index
    authorize_access(:catalog_read?)
    records = relation
    records = records.where(active: params[:active] == "true") if resource == "vehicles" && %w[true false].include?(params[:active])
    render json: records.order(:id).map { |record| serialize(record) }
  end

  def show
    authorize_access(:catalog_read?)
    render json: serialize(relation.find(params[:id]))
  end

  def create
    authorize_write
    record = relation.new
    address = persist(record)
    render json: serialize_with_geocoding(record, address), status: :created
  end

  def update
    authorize_write
    record = relation.find(params[:id])
    address = persist(record)
    render json: serialize_with_geocoding(record, address)
  end

  def cancel
    authorize_write
    relation.find(params[:id]).update!(status: :cancelled)
    head :no_content
  end

  def geocode
    authorize_write
    address = relation.find(params[:id])
    job = GeocodeAddressJob.perform_later(address.id)
    return render_error("Não foi possível iniciar a geocodificação.", :service_unavailable) unless job

    render json: serialize(address), status: :accepted
  rescue RedisClient::Error, ActiveJob::EnqueueError => error
    Rails.logger.error("Address #{address.id}: falha ao enfileirar (#{error.class}).")
    render_error("Não foi possível iniciar a geocodificação.", :service_unavailable)
  end

  private

  def resource = request.path_parameters.fetch(:catalog)

  def relation
    case resource
    when "addresses" then organization.addresses
    when "products" then organization.products
    when "orders" then organization.orders.includes(:address, items: :product_package)
    when "vehicles" then organization.vehicles
    when "product_packages"
      return organization.products.find(params[:product_id]).product_packages if params[:product_id]

      ProductPackage.where(product: organization.products)
    end
  end

  def authorize_write
    authorize_access(resource == "vehicles" ? :fleet_write? : :catalog_write?)
  end

  def persist(record)
    key, fields = RESOURCES.fetch(resource)
    attributes = params.expect(key => fields)
    case record
    when Address
      AddressRegistration.assign(record, attributes).save!
      record
    when Order
      persist_order(record, attributes)
    else
      record.update!(attributes)
      nil
    end
  end

  def persist_order(order, attributes)
    destination = attributes.delete(:address)
    items = attributes.delete(:items)
    if destination && attributes.key?(:address_id)
      invalid_order!(order, :address, "informe o endereço ou o ID, não ambos")
    end

    address = nil
    organization.with_lock do
      order.reload if order.persisted?
      order.assign_attributes(attributes)
      if destination
        current = order.address unless order.address_id.nil? || order.address_id == organization.depot_address_id
        address = AddressRegistration.resolve(organization, destination, current: current)
        address.save! if address.new_record? || address.has_changes_to_save?
        order.address = address
      end
      order.items_attributes = normalized_items(order, items) if items
      order.save!
    end
    address
  end

  def normalized_items(order, items)
    remove = ActiveModel::Type::Boolean.new
    ids = items.filter_map { |item| item[:product_package_id] if item.key?(:total_weight_kg) && !remove.cast(item[:_destroy]) }
    packages = ProductPackage.where(product: organization.products, id: ids).index_by { |package| package.id.to_s }
    items.map do |input|
      item = input.to_h
      next item.except(:total_weight_kg) unless item.key?(:total_weight_kg) && !remove.cast(item[:_destroy])

      invalid_order!(order, :items, "informe o peso total ou a quantidade de embalagens, não ambos") if item.key?(:package_quantity)
      package = packages[item[:product_package_id].to_s]
      invalid_order!(order, :items, "selecione uma embalagem da empresa") unless package
      total = BigDecimal(item.delete(:total_weight_kg).to_s, exception: false)
      unless total&.finite? && total.positive?
        invalid_order!(order, :items, "informe um peso total positivo para #{package.name}")
      end

      if total > package.weight_kg * 2_147_483_647
        invalid_order!(order, :items, "o total de embalagens de #{package.name} excede o limite")
      end
      quantity, remainder = total.divmod(package.weight_kg)
      unless remainder.zero?
        higher = package.weight_kg * (quantity + 1)
        valid = [package.weight_kg * quantity, higher].select(&:positive?).map { |weight| weight.to_s("F").tr(".", ",") }
        invalid_order!(order, :items, "o peso de #{package.name} deve fechar embalagens inteiras. Use #{valid.join(' ou ')} kg")
      end
      item.merge(package_quantity: quantity)
    end
  end

  def invalid_order!(order, field, message)
    order.errors.add(field, message)
    raise ActiveRecord::RecordInvalid, order
  end

  def serialize_with_geocoding(record, address)
    error = AddressRegistration.enqueue(address)
    serialize(record).merge(error ? { geocoding_error: error } : {})
  end

  def serialize(record)
    case record
    when Address then record.as_json(except: :location, methods: %i[latitude longitude])
    when ProductPackage then record.as_json(methods: :volume_m3)
    when Vehicle then record.as_json(methods: :max_volume_m3)
    when Order
      record.as_json.merge(address: record.address.details, items: record.items.map do |item|
        item.as_json.merge(total_weight_kg: (item.package_quantity * item.product_package.weight_kg).to_s("F"))
      end)
    else record.as_json
    end
  end
end
