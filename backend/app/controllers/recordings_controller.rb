class RecordingsController < ApplicationController
  # GET /api/experiments/:experiment_id/recordings
  def index
    recordings = Experiment.find(params[:experiment_id]).recordings.without_raw_data.order(:id)
    render json: recordings.map { |r| self.class.serialize(r) }
  end

  # POST /api/experiments/:experiment_id/recordings?channel_count=4&sample_rate_hz=20000
  # Body: raw bytes (Content-Type: application/octet-stream)
  def create
    experiment = Experiment.find(params[:experiment_id])
    body = request.raw_post.to_s.b
    if body.bytesize > Recording::MAX_BYTES
      return render_error(:content_too_large, "recording exceeds #{Recording::MAX_BYTES} bytes")
    end

    recording = experiment.recordings.build(
      channel_count: int_param(:channel_count),
      sample_rate_hz: int_param(:sample_rate_hz),
      raw_data: body
    )
    authorize!(:create, recording)
    recording.save!
    ProcessRecordingJob.perform_later(recording.id)
    render json: self.class.serialize(recording), status: :accepted # 202: processing happens later
  end

  def show
    render json: self.class.serialize(Recording.without_raw_data.find(params[:id]))
  end

  # GET /api/recordings/:id/window?channel=0&start_s=0&end_s=1&points=1000
  # Returns min/max envelope of one channel over a time window, ready to plot.
  def window
    recording = Recording.find(params[:id])
    return render_error(:conflict, "recording is #{recording.status}, not ready") unless recording.ready?

    channel = int_param(:channel, default: 0, range: 0...recording.channel_count)
    start_s = float_param(:start_s, default: 0.0)
    end_s = float_param(:end_s, default: recording.duration_s)
    points = int_param(:points, default: 1000, range: 10..5000)
    raise BadRequest, "end_s must be greater than start_s" unless end_s > start_s

    rate = recording.sample_rate_hz
    samples = Neural::Decoder.decode_channel(recording.raw_data, recording.channel_count, channel,
                                             from: (start_s * rate).floor, to: (end_s * rate).ceil)
    render json: {
      recording_id: recording.id, channel:, start_s:, end_s:, sample_rate_hz: rate,
      sample_count: samples.size,
      buckets: Neural::Downsample.min_max(samples, points)
    }
  end

  # GET /api/recordings/:id/audio?channel=0
  # One channel as a WAV file, volume-normalized so spikes are audible.
  def audio
    recording = Recording.find(params[:id])
    return render_error(:conflict, "recording is #{recording.status}, not ready") unless recording.ready?

    channel = int_param(:channel, default: 0, range: 0...recording.channel_count)
    samples = Neural::Decoder.decode_channel(recording.raw_data, recording.channel_count, channel)
    send_data Neural::Wav.encode(samples, recording.sample_rate_hz),
              type: "audio/wav", disposition: "inline", filename: "recording-#{recording.id}-ch#{channel}.wav"
  end

  def self.serialize(r)
    r.slice(:id, :experiment_id, :channel_count, :sample_rate_hz, :status, :duration_s, :stats, :error, :created_at)
  end
end
