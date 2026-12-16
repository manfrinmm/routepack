class ImportOrdersJob < ApplicationJob
  def perform(batch_id)
    batch = ImportBatch.find(batch_id)
    batch.with_lock { OrderImport.new(batch).run if batch.processing? }
  end
end
