class PlanningExport < ApplicationRecord
  belongs_to :planning_version
  enum :status, %w[processing complete failed].index_by(&:itself), validate: true
end
