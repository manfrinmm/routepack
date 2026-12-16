class Organization < ApplicationRecord
  has_many :memberships
  has_many :addresses
  has_many :products
  has_many :orders
  has_many :vehicles
  has_many :plannings
  belongs_to :depot_address, class_name: "Address", optional: true

  validates :name, presence: true
  validate :valid_depot

  private

  def valid_depot
    return unless will_save_change_to_depot_address_id? && depot_address_id
    return if depot_address&.organization_id == id && depot_address.ready?

    errors.add(:depot_address_id, "deve ser um endereço confirmado da empresa")
  end
end
