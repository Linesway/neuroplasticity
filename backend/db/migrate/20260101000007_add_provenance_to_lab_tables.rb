# Real datasets need provenance (where a row came from) and recordings need to
# say what kind of signal they hold: raw voltage, or binned features.
class AddProvenanceToLabTables < ActiveRecord::Migration[8.1]
  def change
    change_table :subjects, bulk: true do |t|
      t.string :sex
      t.date :born_on
      t.text :notes
      t.string :external_id, index: { unique: true }
    end

    change_table :experiments, bulk: true do |t|
      t.date :performed_on, index: true
      t.string :task
      t.string :source_url
      t.string :external_id, index: { unique: true }
    end

    change_table :recordings, bulk: true do |t|
      t.string :kind, null: false, default: "broadband", index: true
      t.string :units, null: false, default: "µV"
      t.float :scale, null: false, default: 1.0
      t.jsonb :channel_names, null: false, default: []
    end
  end
end
