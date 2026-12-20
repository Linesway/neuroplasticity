require "test_helper"

# Bulk upsert + SQL aggregation
class TelemetryReadingTest < ActiveSupport::TestCase
  T0 = Time.utc(2026, 1, 1, 10, 0, 0)

  def reading(t, value, device: "imp-1", metric: "battery_mv")
    { device_id: device, metric:, value:, recorded_at: t.iso8601 }
  end

  test "ingests a batch in a single INSERT" do
    rows = (0...100).map { |i| reading(T0 + i.seconds, 3700 + i) }
    assert_queries_count(1) { assert_equal 100, TelemetryReading.ingest!(rows) }
    assert_equal 100, TelemetryReading.count
  end

  test "re-sending the same batch is idempotent; latest value wins" do
    TelemetryReading.ingest!([reading(T0, 1.0)])
    TelemetryReading.ingest!([reading(T0, 2.0)])
    assert_equal 1, TelemetryReading.count
    assert_equal 2.0, TelemetryReading.sole.value
  end

  test "duplicates inside one batch don't blow up" do
    TelemetryReading.ingest!([reading(T0, 1.0), reading(T0, 5.0)])
    assert_equal 5.0, TelemetryReading.sole.value
  end

  test "bad rows reject the whole batch and report their indices" do
    err = assert_raises(TelemetryReading::InvalidBatch) do
      TelemetryReading.ingest!([reading(T0, 1.0), reading(T0, "abc"), { metric: "x", value: 1, recorded_at: T0.iso8601 }])
    end
    assert_equal [1, 2], err.errors.map { |e| e[:index] }
    assert_equal 0, TelemetryReading.count
  end

  test "aggregate buckets by hour with avg/min/max/count" do
    TelemetryReading.ingest!([
      reading(T0 + 5.minutes, 10), reading(T0 + 50.minutes, 20),
      reading(T0 + 70.minutes, 40),
      reading(T0 + 5.minutes, 999, metric: "temp_c"), # other series
      reading(T0 - 1.hour, 999)                        # outside range
    ])
    out = TelemetryReading.aggregate(device_id: "imp-1", metric: "battery_mv", from: T0, to: T0 + 3.hours, bucket: "hour")
    assert_equal 2, out.size
    assert_equal T0, out[0][:bucket]
    assert_equal({ avg: 15.0, min: 10.0, max: 20.0, count: 2 }, out[0].except(:bucket))
    assert_equal 1, out[1][:count]
  end

  test "aggregate rejects unknown buckets (SQL injection guard)" do
    assert_raises(ArgumentError) do
      TelemetryReading.aggregate(device_id: "x", metric: "y", from: T0, to: T0 + 1.hour, bucket: "hour', now()) --")
    end
  end
end
