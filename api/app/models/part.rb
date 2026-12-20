class Part < ApplicationRecord
  has_many :bom_lines, foreign_key: :parent_part_id, inverse_of: :parent_part, dependent: :destroy
  has_many :components, through: :bom_lines, source: :child_part
  has_many :used_in_lines, class_name: "BomLine", foreign_key: :child_part_id, inverse_of: :child_part, dependent: :restrict_with_error
  has_many :work_orders, dependent: :restrict_with_error

  validates :sku, presence: true, uniqueness: true, format: { with: /\A[A-Z0-9-]+\z/, message: "must be UPPER-CASE letters, digits, dashes" }
  validates :name, presence: true
  validates :quantity_on_hand, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  # Recursive BOM explosion
  #
  # "To build `quantity` of this part from scratch, how many of each LEAF
  # (raw, purchased) part do I need?" Returns { part_id => total_qty }.
  # Must be one SQL query (WITH RECURSIVE), not N+1 Ruby recursion.
  def exploded_requirements(quantity = 1)
    sql = <<~SQL
      WITH RECURSIVE tree(part_id, qty) AS (
        SELECT child_part_id, quantity * :qty
          FROM bom_lines WHERE parent_part_id = :root
        UNION ALL
        SELECT b.child_part_id, t.qty * b.quantity
          FROM bom_lines b JOIN tree t ON b.parent_part_id = t.part_id
      )
      SELECT t.part_id, SUM(t.qty)
        FROM tree t
       WHERE NOT EXISTS (SELECT 1 FROM bom_lines b WHERE b.parent_part_id = t.part_id)
       GROUP BY t.part_id
    SQL
    self.class.connection
      .select_rows(self.class.sanitize_sql([sql, { root: id, qty: quantity }]))
      .to_h { |part_id, qty| [part_id.to_i, qty.to_i] }
  end

  # Every part reachable below this one. Used to reject BOM cycles.
  def descendant_ids
    sql = <<~SQL
      WITH RECURSIVE tree(part_id) AS (
        SELECT child_part_id FROM bom_lines WHERE parent_part_id = :root
        UNION
        SELECT b.child_part_id FROM bom_lines b JOIN tree t ON b.parent_part_id = t.part_id
      )
      SELECT part_id FROM tree
    SQL
    self.class.connection.select_values(self.class.sanitize_sql([sql, { root: id }])).map(&:to_i)
  end
end
