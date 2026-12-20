require "test_helper"

# The race condition.
#
# Two operators press "complete" on two different work orders at the same
# instant. Each needs 3 of the 5 ASICs in stock. Exactly one must win.
#
# Transactional tests wrap each test in a transaction that's rolled back,
# which would hide the race (both threads would share one connection). So
# this test uses real commits and cleans up after itself.
class WorkOrderConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  teardown do
    [AuditEvent, WorkOrder, BomLine, Part, User].each(&:delete_all)
  end

  def race(n)
    gate = Queue.new
    threads = Array.new(n) do |i|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop # line every thread up at the start
          yield i
        end
      end
    end
    n.times { gate << :go }
    threads.map(&:value)
  end

  test "competing completions never oversell inventory" do
    engineer = create_user(role: "engineer")
    asic = create_part(sku: "ASIC-RACE", quantity_on_hand: 5)
    implant = create_part(sku: "IMPLANT-RACE")
    BomLine.create!(parent_part: implant, child_part: asic, quantity: 3)
    orders = Array.new(2) { WorkOrder.create!(part: implant, quantity: 1, status: "in_progress") }

    outcomes = race(2) do |i|
      WorkOrder.find(orders[i].id).transition_to!("completed", actor: engineer)
      :ok
    rescue WorkOrder::InsufficientInventory
      :short
    end

    assert_equal %i[ok short], outcomes.sort
    assert_equal 2, asic.reload.quantity_on_hand
    assert_equal 1, implant.reload.quantity_on_hand
  end

  test "double-clicking complete on the SAME order only completes once" do
    engineer = create_user(role: "engineer")
    asic = create_part(sku: "ASIC-DBL", quantity_on_hand: 10)
    implant = create_part(sku: "IMPLANT-DBL")
    BomLine.create!(parent_part: implant, child_part: asic, quantity: 3)
    wo = WorkOrder.create!(part: implant, quantity: 1, status: "in_progress")

    outcomes = race(2) do
      WorkOrder.find(wo.id).transition_to!("completed", actor: engineer)
      :ok
    rescue WorkOrder::InvalidTransition
      :rejected
    end

    assert_equal %i[ok rejected], outcomes.sort
    assert_equal 7, asic.reload.quantity_on_hand
  end
end
