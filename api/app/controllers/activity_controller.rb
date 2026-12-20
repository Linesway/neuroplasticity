# GET /api/activity?before=<id>&limit=50
#
# Keyset ("cursor") pagination: WHERE id < :before ORDER BY id DESC LIMIT n.
# Unlike OFFSET, it stays fast on page 10,000 and never skips/duplicates rows
# when new events arrive while you scroll.
class ActivityController < ApplicationController
  def index
    limit = int_param(:limit, default: 50, range: 1..200)
    before = int_param(:before)
    events = AuditEvent.includes(:actor).order(id: :desc).limit(limit + 1)
    events = events.where(id: ...before) if before
    events = events.where(target_type: params[:target_type], target_id: params[:target_id]) if params[:target_type].present?

    page = events.to_a
    has_more = page.size > limit
    page = page.first(limit)
    render json: {
      data: page.map { |e| { id: e.id, action: e.action, target_type: e.target_type, target_id: e.target_id, data: e.data, created_at: e.created_at, actor: e.actor&.slice(:id, :name) } },
      next_cursor: has_more ? page.last.id : nil
    }
  end
end
