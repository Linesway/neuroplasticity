require "test_helper"

class ExperimentsExtrasTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user
    @experiment = create_experiment(owner: @owner, performed_on: "2020-05-01")
  end

  test "show includes trial summary and permissions" do
    [1.0, 2.0, 4.0].each_with_index { |stop, i| @experiment.trials.create!(number: i, start_s: 0, stop_s: stop) }
    get "/api/experiments/#{@experiment.id}", headers: auth(@owner)
    assert_equal({ "count" => 3, "median_s" => 2.0 }, json["trial_summary"])
    assert_equal({ "update" => true, "upload" => true }, json["permissions"])

    get "/api/experiments/#{@experiment.id}", headers: auth(create_user)
    assert_equal({ "update" => false, "upload" => false }, json["permissions"])
  end

  test "trials endpoint lists trials in order with durations" do
    @experiment.trials.create!(number: 2, start_s: 1, stop_s: 1.5)
    @experiment.trials.create!(number: 1, start_s: 0, stop_s: 0.25)
    get "/api/experiments/#{@experiment.id}/trials", headers: auth(@owner)
    assert_equal [[1, 0.25], [2, 0.5]], json.map { |t| t.values_at("number", "duration_s") }
  end

  test "list is ordered by session date and filterable by subject" do
    newer = create_experiment(performed_on: "2023-01-01")
    get "/api/experiments", headers: auth(@owner)
    assert_equal newer.id, json["data"].first["id"]

    get "/api/experiments", params: { subject_id: @experiment.subject_id }, headers: auth(@owner)
    assert_equal [@experiment.id], json["data"].map { |e| e["id"] }
  end

  test "performed_on can be set on create" do
    post "/api/experiments", params: { experiment: { subject_id: @experiment.subject_id, title: "New", performed_on: "2026-12-01" } }, headers: auth(@owner), as: :json
    assert_response :created
    assert_equal "2026-12-01", json["performed_on"]
  end
end
