class RecordingsController < ApplicationController
  AUDIO_MAX_S = 60 # binned recordings are sonified, which costs ~16k samples per second

  # GET /api/experiments/:experiment_id/recordings
  def index
    recordings = Experiment.find(params[:experiment_id]).recordings.without_raw_data.order(:id)
    render json: recordings.map { |r| self.class.serialize(r) }
  end

  # POST /api/experiments/:experiment_id/recordings
  # Body: a 16-bit PCM .wav file (channels and rate read from its header), or raw interleaved
  # int16 bytes with ?channel_count=4&sample_rate_hz=20000 (Content-Type: application/octet-stream)
  def create
    experiment = Experiment.find(params[:experiment_id])
    body = request.raw_post.to_s.b
    if body.bytesize > Recording::MAX_BYTES
      return render_error(:content_too_large, "recording exceeds #{Recording::MAX_BYTES} bytes")
    end

    recording = experiment.recordings.build(upload_attributes(body))
    authorize!(:create, recording)
    recording.save!
    AuditEvent.record!(actor: current_user, target: experiment, action: "recording.uploaded",
                       data: { recording_id: recording.id, channel_count: recording.channel_count, sample_rate_hz: recording.sample_rate_hz, bytes: body.bytesize })
    ProcessRecordingJob.perform_later(recording.id)
    render json: self.class.serialize(recording), status: :accepted # 202: processing happens later
  end

  def show
    render json: self.class.serialize(Recording.without_raw_data.find(params[:id]))
  end

  # GET /api/recordings/:id/window?channel=0&start_s=0&end_s=1&points=1000
  # Returns min/max envelope of one channel over a time window, ready to plot, in physical units.
  def window
    recording = ready_recording
    channel = int_param(:channel, default: 0, range: 0...recording.channel_count)
    start_s = float_param(:start_s, default: 0.0)
    end_s = float_param(:end_s, default: recording.duration_s)
    points = int_param(:points, default: 1000, range: 10..5000)
    raise BadRequest, "end_s must be greater than start_s" unless end_s > start_s

    rate = recording.sample_rate_hz
    samples = Neural::Decoder.decode_channel(recording.raw_data, recording.channel_count, channel,
                                             from: (start_s * rate).floor, to: (end_s * rate).ceil)
    buckets = Neural::Downsample.min_max(samples, points)
    buckets = buckets.map { |lo, hi| [(lo * recording.scale).round(4), (hi * recording.scale).round(4)] } unless recording.scale == 1.0
    render json: {
      recording_id: recording.id, channel:, channel_name: recording.channel_name(channel), start_s:, end_s:,
      sample_rate_hz: rate, units: recording.units, sample_count: samples.size, buckets:
    }
  end

  # GET /api/recordings/:id/audio?channel=0&start_s=0&end_s=30
  # Raw voltage plays as-is; spike counts are turned into one click per spike.
  def audio
    recording = ready_recording
    raise BadRequest, "#{recording.kind} recordings have no audio" unless recording.audible?

    channel = int_param(:channel, default: 0, range: 0...recording.channel_count)
    rate = recording.sample_rate_hz
    start_s = float_param(:start_s, default: 0.0)
    end_s = float_param(:end_s, default: recording.broadband? ? recording.duration_s : start_s + 30)
    raise BadRequest, "end_s must be greater than start_s" unless end_s > start_s
    raise BadRequest, "at most #{AUDIO_MAX_S} s of binned audio per request" if !recording.broadband? && end_s - start_s > AUDIO_MAX_S

    samples = Neural::Decoder.decode_channel(recording.raw_data, recording.channel_count, channel,
                                             from: (start_s * rate).floor, to: (end_s * rate).ceil)
    samples, rate = Neural::Sonify.clicks(samples, rate, seed: channel), Neural::Sonify::OUT_RATE unless recording.broadband?
    send_data Neural::Wav.encode(samples, rate),
              type: "audio/wav", disposition: "inline", filename: "recording-#{recording.id}-ch#{channel}.wav"
  end

  def self.serialize(r)
    r.slice(:id, :experiment_id, :kind, :units, :scale, :channel_names, :channel_count, :sample_rate_hz,
            :status, :duration_s, :stats, :error, :created_at)
  end

  private

  def ready_recording
    recording = Recording.find(params[:id])
    raise Conflict, "recording is #{recording.status}, not ready" unless recording.ready?

    recording
  end

  def upload_attributes(body)
    return { channel_count: int_param(:channel_count), sample_rate_hz: int_param(:sample_rate_hz), raw_data: body } unless Neural::Wav.wav?(body)

    wav = Neural::Wav.decode(body)
    { channel_count: wav[:channel_count], sample_rate_hz: wav[:sample_rate_hz], raw_data: wav[:data] }
  rescue Neural::Wav::FormatError => e
    raise BadRequest, "invalid WAV file: #{e.message}"
  end
end
