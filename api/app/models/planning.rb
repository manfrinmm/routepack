class Planning < ApplicationRecord
  belongs_to :organization
  belongs_to :created_by, class_name: "User"
  has_and_belongs_to_many :orders
  has_and_belongs_to_many :vehicles
  has_many :planning_versions
  validates :name, :planning_date, presence: true

  def input_snapshot
    { depot: organization.reload.depot_address&.snapshot,
      orders: orders.includes(:address, items: :product_package).order(:id).map(&:snapshot),
      vehicles: vehicles.order(:id).map(&:snapshot) }
  end
end
