# Min/max decimation for plotting.
#
# A 10 s window at 20 kHz is 200,000 samples, but the screen is ~1,000 px
# wide. Averaging would erase spikes (they're ~1 ms wide). Instead, split into
# N buckets and keep [min, max] of each: drawing a vertical line per bucket
# from min to max looks identical to plotting every sample.
module Neural
  module Downsample
    module_function

    def min_max(samples, buckets)
      raise ArgumentError, "buckets must be positive" unless buckets.positive?
      return samples.map { |x| [x, x] } if samples.size <= buckets

      width = samples.size.to_f / buckets
      Array.new(buckets) do |b|
        samples[(b * width).floor...((b + 1) * width).floor].minmax
      end
    end
  end
end
