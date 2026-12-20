# A tiny ERP. Parts, bill of materials (BOM), work orders.
class CreateErpTables < ActiveRecord::Migration[8.0]
  def change
    create_table :parts do |t|
      t.string :sku, null: false, index: { unique: true }
      t.string :name, null: false
      t.integer :quantity_on_hand, null: false, default: 0
      t.timestamps
    end
    # The database is the last line of defence for invariants. Even if
    # application code has a race, stock can never go negative.
    add_check_constraint :parts, "quantity_on_hand >= 0", name: "parts_non_negative_stock"

    create_table :bom_lines do |t|
      t.references :parent_part, null: false, foreign_key: { to_table: :parts }
      t.references :child_part, null: false, foreign_key: { to_table: :parts }
      t.integer :quantity, null: false
      t.timestamps
    end
    add_index :bom_lines, %i[parent_part_id child_part_id], unique: true
    add_check_constraint :bom_lines, "quantity > 0", name: "bom_lines_positive_qty"
    add_check_constraint :bom_lines, "parent_part_id <> child_part_id", name: "bom_lines_no_self_reference"

    create_table :work_orders do |t|
      t.references :part, null: false, foreign_key: true
      t.references :assignee, foreign_key: { to_table: :users }
      t.integer :quantity, null: false
      t.string :status, null: false, default: "draft"
      t.datetime :completed_at
      t.timestamps
    end
    add_index :work_orders, :status
  end
end
