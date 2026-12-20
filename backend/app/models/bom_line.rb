# "parent_part is built from `quantity` x child_part"
class BomLine < ApplicationRecord
  belongs_to :parent_part, class_name: "Part"
  belongs_to :child_part, class_name: "Part"

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :child_part_id, uniqueness: { scope: :parent_part_id }
  validate :no_cycles

  private

  # A BOM must be a DAG. If parent is already somewhere below child, adding
  # parent -> child closes a loop and every explosion would recurse forever.
  def no_cycles
    return unless parent_part && child_part

    if parent_part_id == child_part_id || child_part.descendant_ids.include?(parent_part_id)
      errors.add(:child_part, "would create a cycle in the BOM")
    end
  end
end
