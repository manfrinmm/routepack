class Product < ApplicationRecord
  belongs_to :organization
  has_many :product_packages
  validates :name, :sku, presence: true
  validates :sku, uniqueness: { scope: :organization_id }
end
