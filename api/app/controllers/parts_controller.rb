class PartsController < ApplicationController
  def index
    parts = Part.includes(bom_lines: :child_part).order(:sku)
    render json: parts.map { |p| serialize(p) }
  end

  def show
    render json: serialize(Part.includes(bom_lines: :child_part).find(params[:id]))
  end

  def create
    part = Part.new(params.require(:part).permit(:sku, :name, :quantity_on_hand))
    authorize!(:create, part)
    part.save!
    render json: serialize(part), status: :created
  end

  # GET /api/parts/:id/requirements?quantity=10
  # Raw materials needed vs on hand: the "can we build 10 implants?" question.
  def requirements
    part = Part.find(params[:id])
    quantity = int_param(:quantity, default: 1, range: 1..100_000)
    needs = part.exploded_requirements(quantity)
    leaves = Part.where(id: needs.keys).index_by(&:id)
    render json: {
      part: part.slice(:id, :sku, :name), quantity:,
      requirements: needs.map do |id, qty|
        leaf = leaves.fetch(id)
        { part_id: id, sku: leaf.sku, name: leaf.name, needed: qty, on_hand: leaf.quantity_on_hand, short: [qty - leaf.quantity_on_hand, 0].max }
      end.sort_by { |r| -r[:short] }
    }
  end

  private

  def serialize(p)
    p.slice(:id, :sku, :name, :quantity_on_hand).merge(
      components: p.bom_lines.map { |l| { part_id: l.child_part_id, sku: l.child_part.sku, quantity: l.quantity } }
    )
  end
end
