class CreateImportBatches < ActiveRecord::Migration[8.1]
  def change
    create_table :import_batches do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :filename, null: false
      t.string :status, null: false
      t.binary :file_payload
      t.integer :total_records
      t.jsonb :diagnostics, default: [], null: false
      t.timestamps
    end
  end
end
