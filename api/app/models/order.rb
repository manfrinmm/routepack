class Order < ApplicationRecord
  belongs_to :organization
  belongs_to :address
  has_many :items, class_name: "OrderItem", inverse_of: :order, dependent: :destroy
  accepts_nested_attributes_for :items, allow_destroy: true

  enum :status, %w[pending cancelled].index_by(&:itself), validate: true
  validates :order_number, presence: true, uniqueness: { scope: :organization_id }
  validate :tenant_address
  validate :has_items

  def snapshot
    { id: id, order_number: order_number, address: address.snapshot, items: items.map(&:snapshot) }
  end

  private

  def tenant_address
    errors.add(:address_id, "deve pertencer à empresa") unless address&.organization_id == organization_id
  end

  def has_items
    errors.add(:items, "deve conter ao menos uma embalagem") if items.reject(&:marked_for_destruction?).empty?
  end
end
