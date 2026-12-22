require "test_helper"

class Neural::BinnedStatsTest < ActiveSupport::TestCase
  test "threshold crossings: rate is total spikes over duration" do
    s = Neural::BinnedStats.compute([0, 2, 1, 1], 2, kind: "threshold_crossings") # 4 bins at 2 Hz = 2 s
    assert_equal 4, s[:spike_count]
    assert_in_delta 2.0, s[:spike_rate_hz]
    assert_not s[:dead]
  end

  test "a nearly silent channel is flagged dead" do
    assert Neural::BinnedStats.compute([0] * 199 + [1], 50, kind: "threshold_crossings")[:dead]
  end

  test "other kinds report scaled values and no spike fields" do
    s = Neural::BinnedStats.compute([10, 30], 50, kind: "spiking_band_power", scale: 0.1)
    assert_in_delta 2.0, s[:mean]
    assert_in_delta 3.0, s[:max]
    assert_nil s[:spike_rate_hz]
  end
end
