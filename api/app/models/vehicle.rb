class Vehicle < ApplicationRecord
  self.inheritance_column = nil

  belongs_to :organization
  validates :plate, :type, presence: true
  validates :plate, uniqueness: { scope: :organization_id }
  validates :max_payload_kg, :internal_length_m, :internal_width_m, :internal_height_m, numericality: { greater_than: 0 }
  validates :cost_per_km, numericality: { greater_than_or_equal_to: 0 }

  def max_volume_m3 = internal_length_m * internal_width_m * internal_height_m

  def snapshot
    slice(:id, :plate, :type, :max_payload_kg, :internal_length_m, :internal_width_m, :internal_height_m,
      :cost_per_km, :active).merge(max_volume_m3: max_volume_m3)
  end
end
