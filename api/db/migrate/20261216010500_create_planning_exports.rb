class CreatePlanningExports < ActiveRecord::Migration[8.1]
  def change
    create_table :planning_exports do |t|
      t.references :planning_version, null: false, foreign_key: true, index: { unique: true }
      t.string :status, null: false
      t.text :csv
      t.timestamps
    end
  end
end
