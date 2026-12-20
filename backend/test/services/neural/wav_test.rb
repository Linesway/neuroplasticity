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
