# GET /api/search?q=monkey  — one box that finds subjects, sessions, recordings, parts and work orders.
# Trigram indexes (see migration 9) keep the ILIKEs fast; similarity() ranks the best match first.
class SearchController < ApplicationController
  PER_TYPE = 6

  def index
    q = params[:q].to_s.strip
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    results = q.length >= 2 || q.match?(/\A#?\d+\z/) ? search(q) : []
    render json: { query: q, results:, took_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(1) }
  end

  private

  def search(q)
    like = "%#{ApplicationRecord.sanitize_sql_like(q)}%"
    id = q.delete_prefix("#")[/\A\d+\z/]&.to_i
    subjects(q, like) + experiments(q, like) + recordings(id) + parts(q, like) + work_orders(like, id)
  end

  def by_similarity(column, q) = Arel.sql(ApplicationRecord.sanitize_sql_array(["similarity(#{column}, ?) DESC", q]))

  def subjects(q, like)
    Subject.where("name ILIKE :like OR species ILIKE :like OR external_id ILIKE :like", like:)
           .order(by_similarity("subjects.name", q)).limit(PER_TYPE)
           .map { |s| hit("subject", s.id, s.name, [s.species, s.sex].compact.join(" · "), "/subjects/#{s.id}") }
  end

  def experiments(q, like)
    Experiment.includes(:subject)
              .where("title ILIKE :like OR notes ILIKE :like OR task ILIKE :like OR performed_on::text LIKE :like", like:)
              .order(by_similarity("experiments.title", q), performed_on: :desc).limit(PER_TYPE)
              .map { |e| hit("experiment", e.id, e.title, [e.subject.name, e.status, e.performed_on].compact.join(" · "), "/experiments/#{e.id}") }
  end

  def recordings(id)
    return [] unless id

    Recording.without_raw_data.includes(:experiment).where(id:).map do |r|
      hit("recording", r.id, "Recording ##{r.id} · #{r.kind.tr('_', ' ')}", "#{r.channel_count} ch · #{r.experiment.title}", "/experiments/#{r.experiment_id}#recording-#{r.id}")
    end
  end

  def parts(q, like)
    Part.where("sku ILIKE :like OR name ILIKE :like", like:).order(by_similarity("parts.name", q)).limit(PER_TYPE)
        .map { |p| hit("part", p.id, "#{p.sku} · #{p.name}", "#{p.quantity_on_hand} on hand", "/parts") }
  end

  def work_orders(like, id)
    scope = WorkOrder.includes(:part).joins(:part)
    scope = id ? scope.where(id:) : scope.where("parts.sku ILIKE :like OR parts.name ILIKE :like OR work_orders.status ILIKE :like", like:)
    scope.order(id: :desc).limit(PER_TYPE)
         .map { |w| hit("work_order", w.id, "Work order ##{w.id} · #{w.quantity}× #{w.part.sku}", w.status, "/work-orders") }
  end

  def hit(type, id, title, subtitle, path) = { type:, id:, title:, subtitle:, path: }
end
