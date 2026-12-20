# Neural recordings. Raw samples live in a bytea column to keep the
# stack small. In production you would put them in object storage (S3) and
# keep only metadata + a key here. See docs/architecture.md.
class CreateRecordings < ActiveRecord::Migration[8.0]
  def change
    create_table :recordings do |t|
      t.references :experiment, null: false, foreign_key: true
      t.integer :channel_count, null: false
      t.integer :sample_rate_hz, null: false
      t.binary :raw_data, null: false
      t.string :status, null: false, default: "pending"
      t.float :duration_s
      t.jsonb :stats, null: false, default: []
      t.text :error
      t.timestamps
    end
  end
end
