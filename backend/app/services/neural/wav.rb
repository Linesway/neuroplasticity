# 16-bit PCM WAV: a 44-byte header in front of interleaved little-endian int16
# samples, which is exactly the layout recordings are stored in.
module Neural
  module Wav
    class FormatError < StandardError; end

    PEAK = (0.9 * 32_767).floor

    module_function

    def encode(samples, sample_rate)
      peak = samples.map(&:abs).max.to_i
      scale = peak.zero? ? 0 : PEAK.fdiv(peak)
      pcm = samples.map { |s| (s * scale).round }.pack("s<*")
      header = ["RIFF", 36 + pcm.bytesize, "WAVE", "fmt ", 16, 1, 1, sample_rate, sample_rate * 2, 2, 16, "data", pcm.bytesize].pack("a4Va4a4VvvVVvva4V")
      header + pcm
    end

    def wav?(bytes) = bytes.byteslice(0, 4) == "RIFF" && bytes.byteslice(8, 4) == "WAVE"

    # Returns { channel_count:, sample_rate_hz:, data: } for a 16-bit PCM file.
    def decode(bytes)
      raise FormatError, "not a RIFF/WAVE file" unless wav?(bytes)

      fmt = data = nil
      pos = 12
      while pos + 8 <= bytes.bytesize
        id, size = bytes.byteslice(pos, 8).unpack("a4V")
        body = bytes.byteslice(pos + 8, size)
        fmt = body.unpack("vvVVvv") if id == "fmt "
        data = body if id == "data"
        pos += 8 + size + (size & 1) # chunks are padded to even length
      end
      raise FormatError, "missing fmt or data chunk" unless fmt && data

      format, channels, rate, _byte_rate, _align, bits = fmt
      raise FormatError, "only 16-bit PCM is supported (format #{format}, #{bits}-bit)" unless format == 1 && bits == 16

      { channel_count: channels, sample_rate_hz: rate, data: data.byteslice(0, data.bytesize - (data.bytesize % (2 * channels))) }
    end
  end
end
