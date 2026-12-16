class CreateIntegrations < ActiveRecord::Migration[8.1]
  def change
    create_table :integrations do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :token_digest, null: false
      t.boolean :active, null: false, default: true
      t.datetime :last_received_at
      t.timestamps
      t.index :token_digest, unique: true
      t.index %i[organization_id provider], unique: true
    end
  end
end
