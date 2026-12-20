# Turns the raw interleaved int16 byte stream into per-channel sample arrays.
#
# (Named Neural::, not Signal::, because Ruby already has a core Signal module.)
module Neural
  module Decoder
    BYTES_PER_SAMPLE = 2

    module_function

    # decode("\x01\x00\x02\x00\x03\x00\x04\x00".b, 2) => [[1, 3], [2, 4]]
    def decode(bytes, channel_count)
      frame = BYTES_PER_SAMPLE * channel_count
      raise ArgumentError, "channel_count must be positive" unless channel_count.positive?
      raise ArgumentError, "#{bytes.bytesize} bytes is not a whole number of #{frame}-byte frames" unless (bytes.bytesize % frame).zero?
      return Array.new(channel_count) { [] } if bytes.empty?

      # "s<" = signed 16-bit little-endian. each_slice gives frames; transpose
      # turns frames (rows) into channels (columns).
      bytes.unpack("s<*").each_slice(channel_count).to_a.transpose
    end

    # Decode ONE channel for frames [from, to) without materialising the
    # others. Used by the window endpoint so a 10 s zoom of 1 channel out of
    # 1024 does not decode 1024 channels.
    def decode_channel(bytes, channel_count, channel, from: 0, to: nil)
      raise ArgumentError, "channel #{channel} out of range 0...#{channel_count}" unless (0...channel_count).cover?(channel)

      frame = BYTES_PER_SAMPLE * channel_count
      total = bytes.bytesize / frame
      to = (to || total).clamp(0, total)
      from = from.clamp(0, to)
      slice = bytes.byteslice(from * frame, (to - from) * frame)
      slice.unpack("s<*").each_slice(channel_count).map { |f| f[channel] }
    end
  end
end
