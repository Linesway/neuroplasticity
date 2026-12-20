require "test_helper"

# Per-channel statistics + spike detection
class Neural::StatsTest < ActiveSupport::TestCase
  test "basic stats" do
    s = Neural::Stats.compute([3, -4, 3, -4], 4)
    assert_in_delta(-0.5, s[:mean])
    assert_in_delta 3.5355, s[:rms], 1e-3
    assert_equal(-4, s[:min])
    assert_equal 3, s[:max]
  end

  test "noise sigma uses median absolute value / 0.6745" do
    s = Neural::Stats.compute([1, -1, 2, -2, 100], 1000) # the 100 outlier must not dominate
    assert_in_delta 2 / 0.6745, s[:noise_sigma], 1e-3
  end

  test "counts negative threshold crossings as spikes" do
    noise = Array.new(1000) { |i| i.even? ? 10 : -10 } # sigma ~= 14.8, threshold ~= -66.7
    signal = noise.dup
    [100, 400, 800].each { |i| signal[i] = -200 }
    s = Neural::Stats.compute(signal, 20_000)
    assert_equal 3, s[:spike_count]
    assert_in_delta 3 / (1000 / 20_000.0), s[:spike_rate_hz], 1e-6
  end

  test "ignores crossings inside the 1 ms refractory period" do
    signal = Array.new(1000) { |i| i.even? ? 10 : -10 }
    signal[100] = -200
    signal[105] = -200 # 5 samples later at 20 kHz = 0.25 ms -> same spike
    signal[150] = -200 # 2.5 ms later -> a new spike
    assert_equal 2, Neural::Stats.compute(signal, 20_000)[:spike_count]
  end

  test "flat-line channel reports no spikes (dead electrode)" do
    assert_equal 0, Neural::Stats.compute([0] * 100 + [-5] + [0] * 100, 20_000)[:spike_count]
  end

  test "empty channel" do
    assert_equal 0, Neural::Stats.compute([], 20_000)[:spike_count]
  end
end
