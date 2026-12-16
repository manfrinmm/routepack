class CreateRoutePack < ActiveRecord::Migration[8.1]
  def change
    enable_extension "postgis"

    create_table :organizations do |t|
      t.string :name, null: false
      t.string :document
      t.timestamps
    end
    create_table :users do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :encrypted_password, null: false
      t.timestamps
    end
    add_index :users, :email, unique: true

    create_table :memberships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :organization, null: false, foreign_key: true
      t.string :role, null: false
      t.timestamps
      t.index %i[user_id organization_id], unique: true
    end

    create_table :addresses do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :street, null: false
      t.string :number, null: false
      t.string :complement
      t.string :district
      t.string :city, null: false
      t.string :state, null: false
      t.string :zip_code, null: false
      t.string :place_id
      t.string :formatted_address
      t.string :location_type
      t.string :geocoding_status, default: "pending", null: false
      t.st_point :location, geographic: true, srid: 4326
      t.timestamps
    end
    add_reference :organizations, :depot_address, foreign_key: { to_table: :addresses }

    create_table :products do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :name, null: false
      t.string :sku, null: false
      t.index %i[organization_id sku], unique: true
      t.timestamps
    end
    create_table :product_packages do |t|
      t.references :product, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :units_per_package, null: false
      t.decimal :weight_kg, null: false, precision: 15, scale: 6
      %i[length_m width_m height_m].each { |field| t.decimal field, null: false, precision: 12, scale: 6 }
      t.check_constraint "units_per_package > 0 AND weight_kg > 0 AND length_m > 0 AND width_m > 0 AND height_m > 0",
        name: "positive_package_properties"
      t.timestamps
    end
    create_table :orders do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :address, null: false, foreign_key: true
      t.string :order_number, null: false
      t.string :status, null: false, default: "pending"
      t.index %i[organization_id order_number], unique: true
      t.timestamps
    end
    create_table :order_items do |t|
      t.references :order, null: false, foreign_key: true
      t.references :product_package, null: false, foreign_key: true
      t.integer :package_quantity, null: false
      t.check_constraint "package_quantity > 0", name: "positive_package_quantity"
      t.timestamps
    end
    create_table :vehicles do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :plate, null: false
      t.string :type, null: false
      t.decimal :max_payload_kg, null: false, precision: 15, scale: 6
      %i[internal_length_m internal_width_m internal_height_m].each { |field| t.decimal field, null: false, precision: 12, scale: 6 }
      t.decimal :cost_per_km, null: false, precision: 15, scale: 6
      t.boolean :active, null: false, default: true
      t.index %i[organization_id plate], unique: true
      t.check_constraint "max_payload_kg > 0 AND internal_length_m > 0 AND internal_width_m > 0 AND internal_height_m > 0 AND cost_per_km >= 0",
        name: "valid_vehicle_capacity_and_cost"
      t.timestamps
    end

    create_table :plannings do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.date :planning_date, null: false
      t.timestamps
    end
    create_join_table :plannings, :orders do |t|
      t.index %i[planning_id order_id], unique: true
      t.foreign_key :plannings, on_delete: :cascade
      t.foreign_key :orders
    end
    create_join_table :plannings, :vehicles do |t|
      t.index %i[planning_id vehicle_id], unique: true
      t.foreign_key :plannings, on_delete: :cascade
      t.foreign_key :vehicles
    end
    create_table :planning_versions do |t|
      t.references :planning, null: false, foreign_key: true
      t.integer :number, null: false
      t.string :source, null: false
      t.string :status, null: false
      t.jsonb :snapshot, null: false
      t.jsonb :result
      t.string :error
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :approved_at
      t.index %i[planning_id number], unique: true
      t.timestamps
    end
  end
end
