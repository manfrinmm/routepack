class ImportBatch < ApplicationRecord
  belongs_to :organization
  enum :status, %w[processing complete partial failed].index_by(&:itself), validate: true
end
