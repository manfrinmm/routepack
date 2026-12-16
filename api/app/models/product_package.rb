class ProductPackage < ApplicationRecord
  belongs_to :product
  validates :name, presence: true
  validates :units_per_package, numericality: { only_integer: true, greater_than: 0 }
  validates :weight_kg, :length_m, :width_m, :height_m, numericality: { greater_than: 0 }

  def volume_m3 = length_m * width_m * height_m
end
