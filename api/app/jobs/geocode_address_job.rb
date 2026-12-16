class GeocodeAddressJob < ApplicationJob
  def perform(address_id)
    address = Address.find(address_id)
    updated_at = address.updated_at
    begin
      result = Routing::GeocodingProvider.new.geocode(address)
      address.with_lock do
        return if updated_at != address.updated_at

        if result
          address.coordinates = result.slice(:latitude, :longitude)
          address.update!(result.slice(:formatted_address, :place_id, :location_type)
            .merge(geocoding_status: result[:confirmed] ? :confirmed : :review))
        else
          address.update!(geocoding_status: :review, location: nil, place_id: nil, formatted_address: nil, location_type: nil)
        end
      end
    rescue Routing::ProviderError => error
      Rails.logger.warn("Address #{address.id}: #{error.message}")
      address.with_lock do
        address.update!(geocoding_status: :failed) if updated_at == address.updated_at && !address.confirmed?
      end
    end
  end
end
