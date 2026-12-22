require "test_helper"

class AnalyticsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @subject = create_subject(species: "macaque")
    electrodes = [0, 1].map { |c| @subject.electrodes.create!(channel: c, array_name: "A", row: 0, col: c) }
    @sessions = [["2020-01-01", [[2, 2], [0, 0]], 100_000], ["2021-01-01", [[1, 1], [1, 1]], 300_000]].map do |date, counts, ohms|
      exp = create_experiment(subject: @subject, performed_on: date)
      ProcessRecordingJob.perform_now(create_recording(experiment: exp, channels: counts, sample_rate_hz: 1, kind: "threshold_crossings").id)
      electrodes.each { |e| ImpedanceMeasurement.create!(electrode: e, experiment: exp, ohms:) }
      [[0, 1.0], [1, 3.0]].each { |n, stop| exp.trials.create!(number: n, start_s: 0, stop_s: stop, timeout_ms: 2000) }
      exp
    end
  end

  test "overview totals" do
    get "/api/analytics/overview", headers: auth(@user)
    assert_equal [2, 4, 4, "2020-01-01"], json.values_at("experiments", "trials", "impedance_measurements", "first_session")
  end

  test "stability: active channels, rates and impedance per session, oldest first" do
    get "/api/analytics/stability", params: { subject_id: @subject.id }, headers: auth(@user)
    first, second = json["sessions"]
    assert_equal ["2020-01-01", 2, 1, 1.0, 100.0], first.values_at("date", "channels", "active_channels", "median_rate_hz", "median_impedance_kohm")
    assert_equal [2, 1.0, 300.0], second.values_at("active_channels", "median_rate_hz", "median_impedance_kohm")
  end

  test "heatmap is sessions x channels" do
    get "/api/analytics/heatmap", params: { subject_id: @subject.id, metric: "spike_rate_hz" }, headers: auth(@user)
    assert_equal 2, json["channels"]
    assert_equal [[2.0, 0.0], [1.0, 1.0]], json["values"]

    get "/api/analytics/heatmap", params: { metric: "impedance_kohm" }, headers: auth(@user)
    assert_equal [[100.0, 100.0], [300.0, 300.0]], json["values"]
  end

  test "behavior: trials, timeouts and median duration" do
    get "/api/analytics/behavior", headers: auth(@user)
    assert_equal [2, 1, 2.0], json["sessions"].first.values_at("trials", "timed_out", "median_trial_s")
  end

  test "unknown metric is a 400" do
    get "/api/analytics/heatmap", params: { metric: "vibes" }, headers: auth(@user)
    assert_response :bad_request
  end
end
