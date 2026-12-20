# Per-channel summary statistics, including a classic extracellular spike
# detector: count negative threshold crossings at -4.5 x noise sigma, where
# sigma is estimated robustly as median(|x|) / 0.6745 (Quiroga et al., 2004).
# The median estimator is used because spikes themselves would inflate a
# plain standard deviation.
module Neural
  module Stats
    THRESHOLD_SIGMAS = 4.5
    REFRACTORY_S = 0.001 # a neuron can't fire twice within ~1 ms

    module_function

    def compute(samples, sample_rate_hz)
      return { mean: 0.0, rms: 0.0, min: nil, max: nil, noise_sigma: 0.0, spike_count: 0, spike_rate_hz: 0.0 } if samples.empty?

      n = samples.size
      noise = median(samples.map(&:abs)) / 0.6745
      spikes = noise.zero? ? 0 : count_crossings(samples, -THRESHOLD_SIGMAS * noise, refractory: (sample_rate_hz * REFRACTORY_S).ceil)
      min, max = samples.minmax
      {
        mean: (samples.sum.to_f / n).round(4),
        rms: Math.sqrt(samples.sum { |x| x * x }.to_f / n).round(4),
        min:, max:,
        noise_sigma: noise.round(4),
        spike_count: spikes,
        spike_rate_hz: (spikes / (n.to_f / sample_rate_hz)).round(4)
      }
    end

    # Index i is a crossing when samples[i-1] > threshold >= samples[i].
    # A crossing within `refractory` samples of the previous one is ignored.
    def count_crossings(samples, threshold, refractory:)
      count = 0
      last = -Float::INFINITY
      (1...samples.size).each do |i|
        next unless samples[i - 1] > threshold && samples[i] <= threshold
        next if i - last < refractory

        count += 1
        last = i
      end
      count
    end

    def median(values)
      sorted = values.sort
      mid = sorted.size / 2
      sorted.size.odd? ? sorted[mid].to_f : (sorted[mid - 1] + sorted[mid]) / 2.0
    end
  end
end
