require "test_helper"

class RecordingsUploadTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @owner = create_user
    @experiment = create_experiment(owner: @owner)
  end

  test "a WAV upload takes channels and rate from its header" do
    wav = Neural::Wav.encode([0, 1000, -1000, 0], 8000)
    perform_enqueued_jobs do
      post "/api/experiments/#{@experiment.id}/recordings", params: wav, headers: auth(@owner).merge("Content-Type" => "audio/wav")
    end
    assert_response :accepted
    rec = Recording.find(json["id"])
    assert_equal [1, 8000, "ready", "broadband"], [rec.channel_count, rec.sample_rate_hz, rec.status, rec.kind]
    assert_equal "recording.uploaded", AuditEvent.last.action
  end

  test "a corrupt WAV is a 400" do
    bad = "RIFF\x00\x00\x00\x00WAVEjunk".b
    post "/api/experiments/#{@experiment.id}/recordings", params: bad, headers: auth(@owner).merge("Content-Type" => "audio/wav")
    assert_response :bad_request
  end

  test "window of a binned recording is in physical units" do
    rec = create_recording(experiment: @experiment, channels: [[10, 20, 30, 40]], sample_rate_hz: 50,
                           kind: "spiking_band_power", scale: 0.1, units: "µV")
    ProcessRecordingJob.perform_now(rec.id)
    get "/api/recordings/#{rec.id}/window", params: { points: 10 }, headers: auth(@owner)
    assert_equal "µV", json["units"]
    assert_equal [[1.0, 1.0], [2.0, 2.0], [3.0, 3.0], [4.0, 4.0]], json["buckets"]
  end

  test "spike counts are sonified to 16 kHz audio; kinematics have no audio" do
    tc = create_recording(experiment: @experiment, channels: [[0, 2, 1, 0]], sample_rate_hz: 50, kind: "threshold_crossings")
    ProcessRecordingJob.perform_now(tc.id)
    get "/api/recordings/#{tc.id}/audio", headers: auth(@owner)
    assert_response :ok
    assert_equal 16_000, response.body.byteslice(24, 4).unpack1("V")

    kin = create_recording(experiment: @experiment, channels: [[0, 1]], sample_rate_hz: 50, kind: "kinematics")
    ProcessRecordingJob.perform_now(kin.id)
    get "/api/recordings/#{kin.id}/audio", headers: auth(@owner)
    assert_response :bad_request
  end
end
