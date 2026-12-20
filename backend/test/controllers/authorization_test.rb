require "test_helper"

# Role-based authorization
class AuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    @scientist = create_user(role: "scientist")
    @engineer = create_user(role: "engineer")
    @admin = create_user(role: "admin")
    @part = create_part(sku: "WIDGET")
    @order = WorkOrder.create!(part: @part, quantity: 1)
  end

  def transition(user, to)
    post "/api/work_orders/#{@order.id}/transition", params: { to: }, headers: auth(user), as: :json
  end

  test "scientists cannot run manufacturing" do
    transition(@scientist, "released")
    assert_response :forbidden
    assert_equal "draft", @order.reload.status
  end

  test "engineers and admins can" do
    transition(@engineer, "released")
    assert_response :ok
    transition(@admin, "in_progress")
    assert_response :ok
  end

  test "illegal transition is a 409 with a useful message" do
    transition(@engineer, "completed")
    assert_response :conflict
    assert_match(/draft to completed/, json["message"])
  end

  test "only the owner (or an admin) can edit an experiment" do
    exp = create_experiment(owner: @scientist)
    patch "/api/experiments/#{exp.id}", params: { experiment: { title: "hijacked" } }, headers: auth(@engineer), as: :json
    assert_response :forbidden
    patch "/api/experiments/#{exp.id}", params: { experiment: { title: "renamed" } }, headers: auth(@scientist), as: :json
    assert_response :ok
    patch "/api/experiments/#{exp.id}", params: { experiment: { status: "running" } }, headers: auth(@admin), as: :json
    assert_response :ok
  end

  test "only engineers create parts" do
    post "/api/parts", params: { part: { sku: "NEW-1", name: "New" } }, headers: auth(@scientist), as: :json
    assert_response :forbidden
    post "/api/parts", params: { part: { sku: "NEW-1", name: "New" } }, headers: auth(@engineer), as: :json
    assert_response :created
  end
end
