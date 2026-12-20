# One numeric sample from a device: e.g. (implant-007, battery_mv, 3712.0, t).
class TelemetryReading < ApplicationRecord
  BUCKETS = %w[minute hour day].freeze
  MAX_BATCH = 10_000

  class InvalidBatch < StandardError
    attr_reader :errors

    def initialize(errors)
      @errors = errors
      super("invalid telemetry batch: #{errors.size} bad rows")
    end
  end

  # Idempotent bulk ingest
  #
  # readings: array of hashes with device_id, metric, value, recorded_at (ISO8601)
  # Returns the number of rows written. Re-sending the same batch must not
  # create duplicates (devices retry on flaky links!). Later values win.
  def self.ingest!(readings)
    raise InvalidBatch.new([{ index: nil, error: "batch must have 1..#{MAX_BATCH} rows" }]) unless readings.size.between?(1, MAX_BATCH)

    now = Time.current
    errors = []
    rows = readings.each_with_index.filter_map do |r, i|
      r = r.to_h.symbolize_keys
      row = {
        device_id: r[:device_id].presence || raise(ArgumentError, "device_id missing"),
        metric: r[:metric].presence || raise(ArgumentError, "metric missing"),
        value: Float(r[:value]),
        recorded_at: Time.iso8601(r[:recorded_at].to_s),
        created_at: now
      }
      row
    rescue ArgumentError, TypeError => e
      errors << { index: i, error: e.message }
      nil
    end
    raise InvalidBatch.new(errors) if errors.any?

    # Within one INSERT ... ON CONFLICT, Postgres rejects two rows hitting the
    # same key, so dedupe the batch itself first (last one wins).
    rows = rows.reverse.uniq { |row| row.values_at(:device_id, :metric, :recorded_at) }.reverse
    upsert_all(rows, unique_by: %i[device_id metric recorded_at], update_only: [:value])
    rows.size
  end

  # Time-bucketed aggregation in SQL
  #
  # Returns [{ bucket: Time, avg:, min:, max:, count: }, ...] ordered by bucket.
  def self.aggregate(device_id:, metric:, from:, to:, bucket: "hour")
    raise ArgumentError, "bucket must be one of #{BUCKETS.join(', ')}" unless BUCKETS.include?(bucket)

    # Interpolating is safe ONLY because bucket was checked against a whitelist.
    trunc = "date_trunc('#{bucket}', recorded_at)"
    where(device_id:, metric:, recorded_at: from...to)
      .group(Arel.sql(trunc))
      .order(Arel.sql(trunc))
      .pluck(Arel.sql(trunc), Arel.sql("avg(value)"), Arel.sql("min(value)"), Arel.sql("max(value)"), Arel.sql("count(*)"))
      .map { |b, avg, min, max, count| { bucket: b, avg: avg.to_f.round(4), min:, max:, count: } }
  end
end
