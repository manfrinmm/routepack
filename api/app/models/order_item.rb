class OrderItem < ApplicationRecord
  belongs_to :order, inverse_of: :items
  belongs_to :product_package
  validates :package_quantity, numericality: { only_integer: true, greater_than: 0 }
  validate :tenant_package

  def snapshot
    { id: id, product_package_id: product_package_id, package_name: product_package.name,
      package_quantity: package_quantity, weight_kg: product_package.weight_kg, volume_m3: product_package.volume_m3 }
  end

  private

  def tenant_package
    unless product_package&.product&.organization_id == order&.organization_id
      errors.add(:product_package_id, "deve pertencer à empresa")
    end
  end
end
