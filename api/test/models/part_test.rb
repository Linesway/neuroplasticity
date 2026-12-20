require "test_helper"

# Recursive BOM
class PartTest < ActiveSupport::TestCase
  # implant
  #  |- 4 x thread-assy
  #  |     |- 16 x electrode
  #  |     `- 1  x film
  #  |- 1 x asic
  #  `- 2 x film            (film appears at two levels!)
  setup do
    @implant = create_part(sku: "IMPLANT")
    @thread = create_part(sku: "THREAD-ASSY")
    @electrode = create_part(sku: "ELECTRODE")
    @film = create_part(sku: "FILM")
    @asic = create_part(sku: "ASIC")
    BomLine.create!(parent_part: @implant, child_part: @thread, quantity: 4)
    BomLine.create!(parent_part: @implant, child_part: @asic, quantity: 1)
    BomLine.create!(parent_part: @implant, child_part: @film, quantity: 2)
    BomLine.create!(parent_part: @thread, child_part: @electrode, quantity: 16)
    BomLine.create!(parent_part: @thread, child_part: @film, quantity: 1)
  end

  test "explodes to leaf parts, multiplying down and summing across branches" do
    expected = { @electrode.id => 64 * 3, @film.id => (4 + 2) * 3, @asic.id => 3 }
    assert_equal expected, @implant.exploded_requirements(3)
  end

  test "explosion is a single query regardless of depth" do
    assert_queries_count(1) { @implant.exploded_requirements(1) }
  end

  test "a leaf part has no requirements" do
    assert_equal({}, @electrode.exploded_requirements(10))
  end

  test "rejects BOM cycles" do
    line = BomLine.new(parent_part: @electrode, child_part: @implant, quantity: 1)
    assert_not line.valid?
    assert_includes line.errors[:child_part], "would create a cycle in the BOM"
  end

  test "SKU format" do
    assert_not Part.new(sku: "lower case", name: "x").valid?
  end

  test "stock can never go negative, even bypassing validations" do
    assert_raises(ActiveRecord::StatementInvalid) { @asic.update_column(:quantity_on_hand, -1) }
  end
end
