class CatalogController < ApplicationController
  ADDRESS_FIELDS = %i[street number complement district city state zip_code].freeze
  RESOURCES = {
    "addresses" => [:address, ADDRESS_FIELDS],
    "products" => [:product, %i[name sku]],
    "product_packages" => [:product_package, %i[name units_per_package weight_kg length_m width_m height_m]],
    "orders" => [:order, [:address_id, :order_number, { items: [%i[id product_package_id package_quantity _destroy]] }]],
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
    was_changed = persist(record)
    render json: with_geocoding(record, was_changed), status: :created
  end

  def update
    authorize_write
    record = relation.find(params[:id])
    was_changed = persist(record)
    render json: with_geocoding(record, was_changed)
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
    when "orders" then organization.orders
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
    fields = [*fields, { coordinates: %i[latitude longitude] }] if resource == "addresses"
    attributes = params.expect(key => fields)
    case record
    when Address
      coordinates = attributes.delete(:coordinates)
      record.assign_attributes(attributes)
      if coordinates
        begin
          record.coordinates = coordinates
        rescue ArgumentError, TypeError, KeyError
          record.errors.add(:coordinates, "devem informar latitude e longitude válidas")
          raise ActiveRecord::RecordInvalid, record
        end
      elsif (record.changed.map(&:to_sym) & ADDRESS_FIELDS).any?
        record.assign_attributes(geocoding_status: :pending, location: nil, place_id: nil, formatted_address: nil, location_type: nil)
      end
    when Order
      items = attributes.delete(:items)
      record.assign_attributes(attributes)
      record.items_attributes = items.map(&:to_h) if items
    else
      record.assign_attributes(attributes)
    end
    record.save!
    record.is_a?(Address) && (record.previous_changes.keys.map(&:to_sym) & ADDRESS_FIELDS).any?
  end

  def with_geocoding(record, changed_address)
    if changed_address && record.pending? && ENV["GOOGLE_MAPS_SERVER_KEY"].present?
      job = GeocodeAddressJob.perform_later(record.id)
      raise ActiveJob::EnqueueError unless job
    end
    serialize(record)
  rescue RedisClient::Error, ActiveJob::EnqueueError => error
    Rails.logger.error("Address #{record.id}: falha ao enfileirar (#{error.class}).")
    record.update!(geocoding_status: :failed)
    serialize(record).merge(geocoding_error: "Endereço salvo, mas a geocodificação não pôde ser iniciada.")
  end

  def serialize(record)
    case record
    when Address then record.as_json(except: :location, methods: %i[latitude longitude])
    when ProductPackage then record.as_json(methods: :volume_m3)
    when Vehicle then record.as_json(methods: :max_volume_m3)
    when Order then record.as_json(include: :items)
    else record.as_json
    end
  end
end
