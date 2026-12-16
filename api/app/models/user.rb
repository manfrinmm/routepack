class User < ApplicationRecord
  devise :database_authenticatable, :validatable, :recoverable
  has_many :memberships

  validates :name, presence: true
end
