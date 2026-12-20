require "test_helper"

class TelemetryControllerTest < ActionDispatch::IntegrationTest
  setup { @user = create_user }

  test "ingest + aggregate round trip" do
    t0 = Time.utc(2026, 1, 1)
    readings = (0...120).map { |i| { device_id: "imp-9", metric: "temp_c", value: 37.0, recorded_at: (t0 + i.minutes).iso8601 } }
    post "/api/telemetry", params: { readings: }, headers: auth(@user), as: :json
    assert_response :created
    assert_equal 120, json["ingested"]

    get "/api/telemetry/aggregate",
        params: { device_id: "imp-9", metric: "temp_c", from: t0.iso8601, to: (t0 + 2.hours).iso8601, bucket: "hour" },
        headers: auth(@user)
    assert_response :ok
    assert_equal [60, 60], json.map { |b| b["count"] }
  end

  test "invalid batch is a 422 with row details" do
    post "/api/telemetry", params: { readings: [{ device_id: "a", metric: "b", value: "x", recorded_at: "2026-01-01T00:00:00Z" }] },
                           headers: auth(@user), as: :json
    assert_response :unprocessable_entity
    assert_equal 0, json["details"].first["index"]
  end

  test "bad timestamp is a 400" do
    get "/api/telemetry/aggregate", params: { device_id: "a", metric: "b", from: "yesterday" }, headers: auth(@user)
    assert_response :bad_request
  end
end
