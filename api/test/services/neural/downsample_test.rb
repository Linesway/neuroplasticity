require "test_helper"

# Min/max decimation
class Neural::DownsampleTest < ActiveSupport::TestCase
  test "keeps min and max of each bucket" do
    assert_equal [[1, 5], [-3, 2]], Neural::Downsample.min_max([1, 5, 2, -3], 2)
  end

  test "never loses a one-sample spike" do
    samples = Array.new(20_000, 0)
    samples[12_345] = -500
    out = Neural::Downsample.min_max(samples, 100)
    assert_equal 100, out.size
    assert_equal(-500, out.map(&:first).min)
  end

  test "returns exactly N buckets even when length isn't divisible" do
    out = Neural::Downsample.min_max((1..10).to_a, 3)
    assert_equal 3, out.size
    assert_equal 1, out.first.first
    assert_equal 10, out.last.last
  end

  test "short input is returned as degenerate pairs" do
    assert_equal [[1, 1], [2, 2]], Neural::Downsample.min_max([1, 2], 100)
  end
end
