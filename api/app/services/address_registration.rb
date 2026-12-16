module AddressRegistration
  FIELDS = %i[street number complement district city state zip_code].freeze
  PARAMS = [*FIELDS, { coordinates: %i[latitude longitude] }].freeze

  def self.assign(address, fields)
    attributes = fields.to_h.deep_symbolize_keys
    coordinates = attributes.delete(:coordinates)
    address.assign_attributes(attributes)
    if coordinates
      begin
        address.coordinates = coordinates
      rescue ArgumentError, TypeError, KeyError
        address.errors.add(:coordinates, "devem informar latitude e longitude válidas")
        raise ActiveRecord::RecordInvalid, address
      end
    elsif (address.changed.map(&:to_sym) & FIELDS).any?
      address.assign_attributes(geocoding_status: :pending, location: nil, place_id: nil, formatted_address: nil, location_type: nil)
    end
    address
  end

  def self.resolve(company, fields, current: nil, depot: false)
    attributes = fields.to_h.symbolize_keys
    address = assign(company.addresses.build, attributes)
    return assign(current, attributes.slice(:coordinates)) if same_address?(current, address)
    return address if depot || address.zip_code.blank? || (FIELDS & attributes.keys).empty?

    zip = address.zip_code.delete("-")
    match = company.addresses.where(zip_code: [zip, "#{zip[0, 5]}-#{zip[5, 3]}"])
      .where.not(id: company.depot_address_id).order(:id).detect { |candidate| same_address?(candidate, address) }
    match ? assign(match, attributes.slice(:coordinates)) : address
  end

  def self.same_address?(existing, proposed)
    existing && FIELDS.all? do |field|
      left = existing.public_send(field).to_s.squish.downcase
      right = proposed.public_send(field).to_s.squish.downcase
      field == :zip_code ? left.delete("-") == right.delete("-") : left == right
    end
  end
  private_class_method :same_address?

  def self.enqueue(address)
    return unless address&.pending? && ENV["GOOGLE_MAPS_SERVER_KEY"].present?
    return unless (address.previous_changes.keys.map(&:to_sym) & FIELDS).any?

    raise ActiveJob::EnqueueError unless GeocodeAddressJob.perform_later(address.id)
    nil
  rescue RedisClient::Error, ActiveJob::EnqueueError => error
    Rails.logger.error("Address #{address.id}: falha ao enfileirar (#{error.class}).")
    address.update!(geocoding_status: :failed)
    "Endereço salvo, mas a geocodificação não pôde ser iniciada."
  end
end
