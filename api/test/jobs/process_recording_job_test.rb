require "test_helper"

# Background job
class ProcessRecordingJobTest < ActiveJob::TestCase
  test "computes per-channel stats and marks ready" do
    rec = create_recording(channels: [[1, 2, 3, 4], [10, 10, 10, 10]], sample_rate_hz: 2)
    ProcessRecordingJob.perform_now(rec.id)
    rec.reload
    assert_equal "ready", rec.status
    assert_in_delta 2.0, rec.duration_s
    assert_equal [0, 1], rec.stats.map { |s| s["channel"] }
    assert_in_delta 2.5, rec.stats[0]["mean"]
    assert_equal 10, rec.stats[1]["max"]
  end

  test "is idempotent" do
    rec = create_recording
    ProcessRecordingJob.perform_now(rec.id)
    stamp = rec.reload.updated_at
    ProcessRecordingJob.perform_now(rec.id)
    assert_equal stamp, rec.reload.updated_at, "second run should be a no-op"
  end

  test "records failures on the row instead of crashing" do
    rec = create_recording
    rec.update_column(:raw_data, "\x01\x02\x03".b) # corrupt: 3 bytes is not whole frames
    ProcessRecordingJob.perform_now(rec.id)
    rec.reload
    assert_equal "failed", rec.status
    assert_match(/frame/, rec.error)
  end

  test "deleted recording is silently discarded" do
    assert_nothing_raised { ProcessRecordingJob.perform_now(-1) }
  end
end
