require "test_helper"

# Binary upload + windowed, downsampled reads
class RecordingsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @owner = create_user
    @experiment = create_experiment(owner: @owner)
  end

  def upload(channels, rate: 1000, user: @owner)
    post "/api/experiments/#{@experiment.id}/recordings?channel_count=#{channels.size}&sample_rate_hz=#{rate}",
         params: interleave(channels), headers: auth(user).merge("Content-Type" => "application/octet-stream")
  end

  test "upload stores bytes, returns 202 and enqueues processing" do
    assert_enqueued_with(job: ProcessRecordingJob) { upload([[1, 2], [3, 4]]) }
    assert_response :accepted
    assert_equal "pending", json["status"]
    assert_equal [1, 3, 2, 4].pack("s<*"), Recording.find(json["id"]).raw_data
  end

  test "upload rejects misaligned data with 422" do
    post "/api/experiments/#{@experiment.id}/recordings?channel_count=2&sample_rate_hz=1000",
         params: "\x01\x02\x03".b, headers: auth(@owner).merge("Content-Type" => "application/octet-stream")
    assert_response :unprocessable_entity
  end

  test "only the experiment owner can upload" do
    upload([[1, 2]], user: create_user)
    assert_response :forbidden
  end

  test "responses never include raw bytes" do
    perform_enqueued_jobs { upload([[1, 2, 3, 4]]) }
    get "/api/experiments/#{@experiment.id}/recordings", headers: auth(@owner)
    assert_not json.first.key?("raw_data")
  end

  test "window returns min/max buckets for a time range of one channel" do
    ch0 = Array.new(1000) { |i| i } # ramp up
    ch1 = Array.new(1000) { |i| -i } # ramp down
    perform_enqueued_jobs { upload([ch0, ch1], rate: 1000) }
    id = json["id"]
    get "/api/recordings/#{id}/window", params: { channel: 1, start_s: 0.5, end_s: 0.6, points: 10 }, headers: auth(@owner)
    assert_response :ok
    assert_equal 100, json["sample_count"]
    assert_equal 10, json["buckets"].size
    assert_equal [-509, -500], json["buckets"].first
  end

  test "window on unprocessed recording is a 409" do
    rec = create_recording(experiment: @experiment)
    get "/api/recordings/#{rec.id}/window", headers: auth(@owner)
    assert_response :conflict
  end

  test "window validates params" do
    rec = create_recording(experiment: @experiment)
    ProcessRecordingJob.perform_now(rec.id)
    get "/api/recordings/#{rec.id}/window", params: { channel: 99 }, headers: auth(@owner)
    assert_response :bad_request
    get "/api/recordings/#{rec.id}/window", params: { start_s: 1, end_s: 0.5 }, headers: auth(@owner)
    assert_response :bad_request
  end

  test "audio returns one channel as a WAV file" do
    rec = create_recording(experiment: @experiment, channels: [[1, 2, 3, 4], [0, 50, -100, 0]])
    ProcessRecordingJob.perform_now(rec.id)
    get "/api/recordings/#{rec.id}/audio", params: { channel: 1 }, headers: auth(@owner)
    assert_response :ok
    assert_equal "audio/wav", response.media_type
    assert_equal "RIFF", response.body.byteslice(0, 4)
    assert_equal [0, Neural::Wav::PEAK / 2, -Neural::Wav::PEAK, 0], response.body.byteslice(44..).unpack("s<*")
  end

  test "audio needs a ready recording, a valid channel and a login" do
    rec = create_recording(experiment: @experiment)
    get "/api/recordings/#{rec.id}/audio", headers: auth(@owner)
    assert_response :conflict
    ProcessRecordingJob.perform_now(rec.id)
    get "/api/recordings/#{rec.id}/audio", params: { channel: 2 }, headers: auth(@owner)
    assert_response :bad_request
    get "/api/recordings/#{rec.id}/audio"
    assert_response :unauthorized
  end
end
