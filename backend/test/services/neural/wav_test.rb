require "test_helper"

class Neural::WavTest < ActiveSupport::TestCase
  def parse(wav)
    riff, size, wave, fmt, _fmt_len, format, channels, rate, _byte_rate, _align, bits, data, data_len = wav.unpack("a4Va4a4VvvVVvva4V")
    { riff:, size:, wave:, fmt:, format:, channels:, rate:, bits:, data:, data_len:, samples: wav.byteslice(44..).unpack("s<*") }
  end

  test "writes a valid 16-bit mono PCM header" do
    w = parse(Neural::Wav.encode([0, 10, -10], 20_000))
    assert_equal %w[RIFF WAVE fmt\  data], [w[:riff], w[:wave], w[:fmt], w[:data]]
    assert_equal [1, 1, 20_000, 16], [w[:format], w[:channels], w[:rate], w[:bits]]
    assert_equal 6, w[:data_len]
    assert_equal 36 + 6, w[:size]
  end

  test "scales the loudest sample to 90% of full scale, keeping the shape" do
    samples = parse(Neural::Wav.encode([0, 100, -200, 50], 1000))[:samples]
    assert_equal(-Neural::Wav::PEAK, samples[2])
    assert_in_delta Neural::Wav::PEAK / 2.0, samples[1], 1
    assert_equal 0, samples[0]
  end

  test "a flat channel stays silent" do
    assert_equal [0, 0, 0], parse(Neural::Wav.encode([0, 0, 0], 1000))[:samples]
  end
end

class Neural::WavDecodeTest < ActiveSupport::TestCase
  def stereo_wav(frames, rate: 8000)
    pcm = frames.flatten.pack("s<*")
    ["RIFF", 36 + pcm.bytesize, "WAVE", "fmt ", 16, 1, 2, rate, rate * 4, 4, 16, "data", pcm.bytesize].pack("a4Va4a4VvvVVvva4V") + pcm
  end

  test "reads channels, rate and the interleaved samples" do
    wav = Neural::Wav.decode(stereo_wav([[1, -1], [2, -2]]))
    assert_equal 2, wav[:channel_count]
    assert_equal 8000, wav[:sample_rate_hz]
    assert_equal [1, -1, 2, -2], wav[:data].unpack("s<*")
  end

  test "round-trips what encode writes" do
    wav = Neural::Wav.decode(Neural::Wav.encode([0, 100, -100], 1000))
    assert_equal [1, 1000], wav.values_at(:channel_count, :sample_rate_hz)
    assert_equal 3, wav[:data].bytesize / 2
  end

  test "rejects non-PCM and non-WAV input" do
    assert_raises(Neural::Wav::FormatError) { Neural::Wav.decode("hello world, not a wav".b) }
    float = stereo_wav([[1, 1]]).dup.tap { |b| b[20, 2] = [3].pack("v") } # format 3 = IEEE float
    assert_raises(Neural::Wav::FormatError) { Neural::Wav.decode(float) }
  end
end
