class WorkOrdersController < ApplicationController
  def index
    orders = WorkOrder.includes(:part, :assignee).order(id: :desc)
    orders = orders.where(status: params[:status]) if params[:status].present?
    render json: orders.map { |o| serialize(o) }
  end

  def show
    render json: serialize(WorkOrder.includes(:part, :assignee).find(params[:id]))
  end

  def create
    order = WorkOrder.new(params.require(:work_order).permit(:part_id, :quantity, :assignee_id))
    authorize!(:create, order)
    order.save!
    AuditEvent.record!(actor: current_user, target: order, action: "work_order.created", data: { quantity: order.quantity })
    render json: serialize(order), status: :created
  end

  # POST /api/work_orders/:id/transition { to: "released" }
  def transition
    order = WorkOrder.find(params[:id])
    authorize!(:transition, order)
    order.transition_to!(params.require(:to), actor: current_user)
    render json: serialize(order.reload)
  rescue WorkOrder::InvalidTransition => e
    render_error(:conflict, e.message)
  rescue WorkOrder::InsufficientInventory => e
    render_error(:unprocessable_entity, e.message, details: e.shortages)
  end

  private

  def serialize(o)
    {
      id: o.id, quantity: o.quantity, status: o.status, completed_at: o.completed_at,
      allowed_transitions: WorkOrder::TRANSITIONS.fetch(o.status),
      part: o.part.slice(:id, :sku, :name),
      assignee: o.assignee&.slice(:id, :name)
    }
  end
end
