# Device telemetry (time series).
class CreateTelemetryReadings < ActiveRecord::Migration[8.0]
  def change
    create_table :telemetry_readings do |t|
      t.string :device_id, null: false
      t.string :metric, null: false
      t.float :value, null: false
      t.datetime :recorded_at, null: false
      t.datetime :created_at, null: false
    end
    # Unique index does double duty: makes ingest idempotent (upsert target)
    # AND serves the (device, metric, time range) query used by aggregate.
    add_index :telemetry_readings, %i[device_id metric recorded_at], unique: true, name: "idx_telemetry_series"
  end
end
