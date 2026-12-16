class PlanningVersion < ApplicationRecord
  belongs_to :planning
  belongs_to :approved_by, class_name: "User", optional: true
  has_many :planning_attempts
  enum :source, %w[optimization manual].index_by(&:itself), validate: true
  enum :status, %w[processing complete partial infeasible failed].index_by(&:itself), validate: true
  validates :number, numericality: { only_integer: true, greater_than: 0 }
  validates :snapshot, presence: true
  attr_readonly :planning_id, :source, :number, :snapshot
end
