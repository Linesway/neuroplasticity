require "test_helper"

# State machine + transactional inventory
class WorkOrderTest < ActiveSupport::TestCase
  setup do
    @engineer = create_user(role: "engineer")
    @thread = create_part(sku: "THREAD", quantity_on_hand: 0)
    @electrode = create_part(sku: "ELEC", quantity_on_hand: 100)
    @film = create_part(sku: "FILM", quantity_on_hand: 10)
    BomLine.create!(parent_part: @thread, child_part: @electrode, quantity: 16)
    BomLine.create!(parent_part: @thread, child_part: @film, quantity: 1)
  end

  def order(status: "in_progress", quantity: 2)
    WorkOrder.create!(part: @thread, quantity:, status:)
  end

  test "happy path transitions" do
    wo = order(status: "draft")
    %w[released in_progress completed].each { |s| wo.transition_to!(s, actor: @engineer) }
    assert_equal "completed", wo.reload.status
    assert wo.completed_at
  end

  test "illegal transitions raise and change nothing" do
    wo = order(status: "draft")
    assert_raises(WorkOrder::InvalidTransition) { wo.transition_to!("completed", actor: @engineer) }
    assert_raises(WorkOrder::InvalidTransition) { wo.transition_to!("bogus", actor: @engineer) }
    assert_equal "draft", wo.reload.status
  end

  test "terminal states are terminal" do
    assert_not order(status: "cancelled").can_transition_to?("released")
    assert_not order(status: "completed").can_transition_to?("cancelled")
  end

  test "completing consumes components and adds finished stock" do
    order(quantity: 2).transition_to!("completed", actor: @engineer)
    assert_equal 100 - 32, @electrode.reload.quantity_on_hand
    assert_equal 10 - 2, @film.reload.quantity_on_hand
    assert_equal 2, @thread.reload.quantity_on_hand
  end

  test "insufficient stock: nothing changes and shortages are reported" do
    wo = order(quantity: 7) # needs 112 electrodes, have 100
    err = assert_raises(WorkOrder::InsufficientInventory) { wo.transition_to!("completed", actor: @engineer) }
    assert_equal [{ sku: "ELEC", needed: 112, on_hand: 100 }], err.shortages
    assert_equal 100, @electrode.reload.quantity_on_hand
    assert_equal 10, @film.reload.quantity_on_hand, "partial consumption must roll back"
    assert_equal "in_progress", wo.reload.status
  end

  test "every transition writes an audit event" do
    wo = order(status: "draft")
    wo.transition_to!("released", actor: @engineer)
    ev = AuditEvent.where(target: wo).sole
    assert_equal "work_order.released", ev.action
    assert_equal @engineer, ev.actor
    assert_equal({ "from" => "draft", "to" => "released" }, ev.data)
  end

  test "audit events are immutable" do
    wo = order(status: "draft")
    wo.transition_to!("released", actor: @engineer)
    assert_raises(ActiveRecord::ReadOnlyRecord) { AuditEvent.last.update!(action: "tampered") }
  end
end
