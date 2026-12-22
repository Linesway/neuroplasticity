# Runs after upload: decode every channel, compute stats, mark ready.
#
# Properties a good job has:
#   * idempotent: running twice is harmless (queues deliver at-least-once)
#   * visible state: pending -> processing -> ready | failed
#   * failures are recorded on the row so the UI can show them
class ProcessRecordingJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound # recording deleted before we ran

  def perform(recording_id)
    recording = Recording.find(recording_id)
    return if recording.ready?

    begin
      recording.update!(status: "processing", error: nil)
      channels = Neural::Decoder.decode(recording.raw_data, recording.channel_count)
      stats = channels.each_with_index.map { |samples, i| { channel: i, **channel_stats(recording, samples) } }
      recording.update!(status: "ready", stats:, duration_s: recording.frame_count.to_f / recording.sample_rate_hz)
    rescue StandardError => e
      # Bad data won't get better on retry, so record the failure and stop
      # instead of re-raising into the queue's retry loop. update_columns
      # skips validations: the row may be invalid, which is WHY we failed.
      recording.update_columns(status: "failed", error: "#{e.class}: #{e.message}", updated_at: Time.current)
    end
  end

  private

  def channel_stats(recording, samples)
    if recording.broadband?
      stats = Neural::Stats.compute(samples, recording.sample_rate_hz)
      stats.merge(dead: stats[:noise_sigma].zero?)
    else
      Neural::BinnedStats.compute(samples, recording.sample_rate_hz, kind: recording.kind, scale: recording.scale)
    end
  end
end
