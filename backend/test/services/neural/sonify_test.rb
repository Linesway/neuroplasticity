require "test_helper"

class Neural::SonifyTest < ActiveSupport::TestCase
  test "one click per spike, silence elsewhere" do
    out = Neural::Sonify.clicks([0, 3, 0], 50, out_rate: 16_000)
    per_bin = 16_000 / 50
    assert_equal 3 * per_bin, out.size
    assert out.first(per_bin).all?(&:zero?)
    assert out.last(per_bin - Neural::Sonify::CLICK.size).all?(&:zero?)
    assert out[per_bin, per_bin + Neural::Sonify::CLICK.size].any?(&:negative?)
  end

  test "deterministic for a seed" do
    assert_equal Neural::Sonify.clicks([2, 1], 50, seed: 7), Neural::Sonify.clicks([2, 1], 50, seed: 7)
  end
end
