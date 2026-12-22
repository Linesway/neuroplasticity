# Per-channel stats for binned recordings (one value per 20 ms bin, not raw voltage).
# For threshold crossings each value is a spike count, so the rate is just sum / duration.
module Neural
  module BinnedStats
    SILENT_RATE_HZ = 0.5 # below this a channel is treated as not recording any neuron

    module_function

    def compute(values, sample_rate_hz, kind:, scale: 1.0)
      n = values.size
      return { mean: 0.0, rms: 0.0, min: nil, max: nil, dead: true } if n.zero?

      min, max = values.minmax
      stats = {
        mean: (values.sum * scale / n).round(4),
        rms: (Math.sqrt(values.sum { |x| x * x }.to_f / n) * scale).round(4),
        min: (min * scale).round(4),
        max: (max * scale).round(4)
      }
      return stats.merge(dead: max == min) unless kind == "threshold_crossings"

      count = values.sum
      rate = (count / (n.to_f / sample_rate_hz)).round(4)
      stats.merge(spike_count: count, spike_rate_hz: rate, dead: rate < SILENT_RATE_HZ)
    end
  end
end
