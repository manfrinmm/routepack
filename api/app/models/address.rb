class Address < ApplicationRecord
  belongs_to :organization
  validates :street, :number, :city, :state, :zip_code, presence: true
  enum :geocoding_status, %w[pending review confirmed failed].index_by(&:itself), validate: true

  def ready? = confirmed? && location.present?

  def coordinates=(pair)
    latitude = Float(pair.fetch(:latitude))
    longitude = Float(pair.fetch(:longitude))
    unless latitude.between?(-90, 90) && longitude.between?(-180, 180)
      raise ArgumentError, "Coordenadas fora dos limites."
    end

    self.location = "POINT(#{longitude} #{latitude})"
    self.geocoding_status = :confirmed
  end

  def latitude = location&.y
  def longitude = location&.x

  def snapshot
    { id: id, street: street, number: number, complement: complement, city: city, state: state,
      zip_code: zip_code, latitude: latitude, longitude: longitude, ready: ready? }
  end

  def details
    snapshot.merge(district: district, geocoding_status: geocoding_status)
  end
end
