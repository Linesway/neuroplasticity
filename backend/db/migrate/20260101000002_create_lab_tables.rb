# The "lab" side of the platform.
class CreateLabTables < ActiveRecord::Migration[8.0]
  def change
    create_table :subjects do |t|
      t.string :name, null: false, index: { unique: true }
      t.string :species, null: false
      t.date :implanted_on
      t.timestamps
    end

    create_table :experiments do |t|
      t.references :subject, null: false, foreign_key: true
      t.references :owner, null: false, foreign_key: { to_table: :users }
      t.string :title, null: false
      t.text :notes
      t.string :status, null: false, default: "planned"
      t.timestamps
    end
    add_index :experiments, :status
  end
end
