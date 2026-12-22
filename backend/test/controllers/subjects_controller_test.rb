require "test_helper"

class SubjectsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @scientist = create_user
    @subject = create_subject(name: "Monkey N", species: "macaque")
    @electrode = @subject.electrodes.create!(channel: 0, array_name: "Lateral", row: 2, col: 3)
  end

  test "index includes counts" do
    create_experiment(subject: @subject, performed_on: "2021-03-09")
    get "/api/subjects", headers: auth(@scientist)
    row = json.find { |s| s["name"] == "Monkey N" }
    assert_equal [1, 1, "2021-03-09"], row.values_at("experiment_count", "electrode_count", "last_session")
  end

  test "show returns the electrode map with latest impedance and firing rate" do
    old = create_experiment(subject: @subject, performed_on: "2020-01-01")
    new = create_experiment(subject: @subject, performed_on: "2021-01-01")
    ImpedanceMeasurement.create!(electrode: @electrode, experiment: old, ohms: 50_000)
    ImpedanceMeasurement.create!(electrode: @electrode, experiment: new, ohms: 90_000)
    rec = create_recording(experiment: new, channels: [[1, 1, 0, 0]], sample_rate_hz: 2, kind: "threshold_crossings")
    ProcessRecordingJob.perform_now(rec.id)

    get "/api/subjects/#{@subject.id}", headers: auth(@scientist)
    e = json["electrodes"].sole
    assert_equal [2, 3, 90_000.0, 1.0], e.values_at("row", "col", "impedance_ohm", "spike_rate_hz")
    assert json.dig("permissions", "update")
  end

  test "create and update are audited" do
    post "/api/subjects", params: { subject: { name: "Pager", species: "macaque", sex: "M" } }, headers: auth(@scientist), as: :json
    assert_response :created
    patch "/api/subjects/#{json['id']}", params: { subject: { notes: "explanted" } }, headers: auth(@scientist), as: :json
    assert_response :ok
    assert_equal "explanted", json["notes"]
    assert_equal %w[subject.created subject.updated], AuditEvent.order(:id).pluck(:action)
  end

  test "engineers cannot edit subjects" do
    patch "/api/subjects/#{@subject.id}", params: { subject: { notes: "x" } }, headers: auth(create_user(role: "engineer")), as: :json
    assert_response :forbidden
  end

  test "invalid species is a 422 with details" do
    patch "/api/subjects/#{@subject.id}", params: { subject: { species: "dragon" } }, headers: auth(@scientist), as: :json
    assert_response :unprocessable_entity
    assert json.dig("details", "species")
  end
end
