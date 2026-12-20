require "test_helper"

# Binary decoding
class Neural::DecoderTest < ActiveSupport::TestCase
  test "de-interleaves little-endian int16 frames into channels" do
    bytes = [1, 2, 3, 4].pack("s<*") # frame0: ch0=1 ch1=2 | frame1: ch0=3 ch1=4
    assert_equal [[1, 3], [2, 4]], Neural::Decoder.decode(bytes, 2)
  end

  test "handles negative samples (signed!)" do
    bytes = "\xFF\xFF\x00\x80".b # -1, -32768
    assert_equal [[-1, -32_768]], Neural::Decoder.decode(bytes, 1)
  end

  test "is little-endian" do
    assert_equal [[256]], Neural::Decoder.decode("\x00\x01".b, 1)
  end

  test "rejects partial frames" do
    assert_raises(ArgumentError) { Neural::Decoder.decode([1, 2, 3].pack("s<*"), 2) }
  end

  test "empty input gives empty channels" do
    assert_equal [[], [], []], Neural::Decoder.decode("".b, 3)
  end

  test "round-trips many channels" do
    channels = Array.new(8) { |c| Array.new(100) { |t| (c * 1000) - t } }
    assert_equal channels, Neural::Decoder.decode(interleave(channels), 8)
  end

  test "decode_channel extracts one channel over a frame range" do
    channels = [[10, 11, 12, 13, 14], [20, 21, 22, 23, 24], [30, 31, 32, 33, 34]]
    bytes = interleave(channels)
    assert_equal [21, 22, 23], Neural::Decoder.decode_channel(bytes, 3, 1, from: 1, to: 4)
    assert_equal [30, 31, 32, 33, 34], Neural::Decoder.decode_channel(bytes, 3, 2)
    assert_equal [13, 14], Neural::Decoder.decode_channel(bytes, 3, 0, from: 3, to: 999), "clamps to end"
    assert_raises(ArgumentError) { Neural::Decoder.decode_channel(bytes, 3, 3) }
  end
end
