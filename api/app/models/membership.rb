class Membership < ApplicationRecord
  belongs_to :user
  belongs_to :organization
  enum :role, %w[administrator planner coordinator dispatch].index_by(&:itself), validate: true
end
