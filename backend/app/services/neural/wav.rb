module Neural
  # One channel of samples -> a playable 16-bit mono WAV file.
  module Wav
    PEAK = (0.9 * 32_767).floor  # loudest sample lands at 90% of full scale

    module_function

    def encode(samples, sample_rate)
      peak = samples.map(&:abs).max.to_i
      scale = peak.zero? ? 0 : PEAK.fdiv(peak)  # a dead (flat) channel stays silent
      pcm = samples.map { |s| (s * scale).round }.pack("s<*")
      header = [
        "RIFF", 36 + pcm.bytesize, "WAVE",
        "fmt ", 16, 1, 1, sample_rate, sample_rate * 2, 2, 16,  # PCM, mono, rate, byte rate, block align, bits
        "data", pcm.bytesize
      ].pack("a4Va4a4VvvVVvva4V")
      header + pcm
    end
  end
end
