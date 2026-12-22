# Turns binned spike counts into audio the way an electrophysiology rig's speaker
# sounds: one short click per spike, placed at a random moment inside its bin.
module Neural
  module Sonify
    OUT_RATE = 16_000
    CLICK = [0, -9000, -16_000, -8000, 4000, 7000, 4000, 1500, 0].freeze # ~0.5 ms spike shape

    module_function

    def clicks(counts, bin_rate_hz, out_rate: OUT_RATE, seed: 0)
      per_bin = out_rate / bin_rate_hz
      out = Array.new(counts.size * per_bin, 0)
      rng = Random.new(seed)
      counts.each_with_index do |count, bin|
        count.clamp(0, 50).times do
          at = bin * per_bin + rng.rand(per_bin)
          CLICK.each_with_index { |v, k| out[at + k] += v if at + k < out.size }
        end
      end
      out.map! { |x| x.clamp(-32_768, 32_767) }
    end
  end
end
