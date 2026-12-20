# A request to build `quantity` of `part`.
#
#   draft -> released -> in_progress -> completed
#     \________\_____________\________-> cancelled
class WorkOrder < ApplicationRecord
  class InvalidTransition < StandardError; end

  class InsufficientInventory < StandardError
    attr_reader :shortages

    def initialize(shortages)
      @shortages = shortages
      super("insufficient inventory: " + shortages.map { |s| "#{s[:sku]} need #{s[:needed]} have #{s[:on_hand]}" }.join(", "))
    end
  end

  TRANSITIONS = {
    "draft" => %w[released cancelled],
    "released" => %w[in_progress cancelled],
    "in_progress" => %w[completed cancelled],
    "completed" => [],
    "cancelled" => []
  }.freeze

  belongs_to :part
  belongs_to :assignee, class_name: "User", optional: true
  has_many :audit_events, as: :target, dependent: :destroy

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :status, inclusion: { in: TRANSITIONS.keys }

  # State machine
  def can_transition_to?(new_status) = TRANSITIONS.fetch(status, []).include?(new_status)

  def transition_to!(new_status, actor:)
    return complete!(actor:) if new_status == "completed"

    with_lock do # SELECT ... FOR UPDATE, then re-check on fresh data
      raise InvalidTransition, "cannot go from #{status} to #{new_status}" unless can_transition_to?(new_status)

      from = status
      update!(status: new_status)
      AuditEvent.record!(actor:, target: self, action: "work_order.#{new_status}", data: { from:, to: new_status })
    end
    self
  end

  private

  # Atomic inventory consumption
  #
  # Completing consumes the DIRECT components (sub-assemblies are built by
  # their own work orders) and adds `quantity` finished parts to stock.
  # Must be all-or-nothing and correct when two people click "complete" on
  # competing orders at the same moment.
  def complete!(actor:)
    transaction do
      lock! # re-reads this row FOR UPDATE: stops double-completion of the same order
      raise InvalidTransition, "cannot go from #{status} to completed" unless can_transition_to?("completed")

      lines = part.bom_lines.to_a
      # Lock every row we will touch, ALWAYS in id order. Two transactions that
      # lock the same rows in different orders can deadlock.
      ids = (lines.map(&:child_part_id) + [part_id]).uniq.sort
      stock = Part.where(id: ids).order(:id).lock.index_by(&:id)

      shortages = lines.filter_map do |line|
        needed = line.quantity * quantity
        have = stock.fetch(line.child_part_id).quantity_on_hand
        { sku: stock[line.child_part_id].sku, needed:, on_hand: have } if have < needed
      end
      raise InsufficientInventory.new(shortages) if shortages.any?

      lines.each { |line| stock[line.child_part_id].decrement!(:quantity_on_hand, line.quantity * quantity) }
      stock[part_id].increment!(:quantity_on_hand, quantity)
      update!(status: "completed", completed_at: Time.current)
      AuditEvent.record!(actor:, target: self, action: "work_order.completed",
                         data: { from: "in_progress", to: "completed", consumed: lines.to_h { |l| [stock[l.child_part_id].sku, l.quantity * quantity] } })
    end
    self
  end
end
