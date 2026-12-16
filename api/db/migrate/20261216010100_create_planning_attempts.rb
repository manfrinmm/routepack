class CreatePlanningAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :planning_attempts do |t|
      t.references :planning_version, null: false, foreign_key: true
      t.string :solver, null: false
      t.jsonb :parameters, null: false
      t.string :status, null: false
      t.integer :duration_ms
      t.string :error
      t.timestamps
    end
  end
end
