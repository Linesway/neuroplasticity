class ExperimentsController < ApplicationController
  PER_PAGE_MAX = 100

  # GET /api/experiments?status=&q=&mine=1&subject_id=&page=&per_page=
  def index
    scope = Experiment.includes(:subject, :owner).newest_first
    scope = scope.where(status: params[:status]) if params[:status].present?
    scope = scope.where(subject_id: int_param(:subject_id)) if params[:subject_id].present?
    scope = scope.search(params[:q]) if params[:q].present?
    scope = scope.owned_by(current_user) if params[:mine] == "1"

    page = int_param(:page, default: 1, range: 1..)
    per_page = int_param(:per_page, default: 25, range: 1..PER_PAGE_MAX)
    total = scope.count
    records = scope.offset((page - 1) * per_page).limit(per_page)

    render json: { data: records.map { |e| serialize(e) }, meta: { page:, per_page:, total: } }
  end

  def show
    experiment = Experiment.includes(:subject, :owner).find(params[:id])
    recordings = experiment.recordings.without_raw_data.order(:id)
    durations = experiment.trials.pluck(Arel.sql("stop_s - start_s"))
    render json: serialize(experiment).merge(
      recordings: recordings.map { |r| RecordingsController.serialize(r) },
      trial_summary: { count: durations.size, median_s: median(durations)&.round(3) },
      permissions: { update: Policy.can?(current_user, :update, experiment), upload: experiment.owner_id == current_user.id || current_user.admin? }
    )
  end

  # GET /api/experiments/:id/trials
  def trials
    experiment = Experiment.find(params[:id])
    render json: experiment.trials.map { |t|
      t.slice(:number, :run_id, :start_s, :stop_s, :index_target, :mrs_target, :target_style, :timeout_ms).merge(duration_s: t.duration_s.round(3))
    }
  end

  def create
    experiment = Experiment.new(experiment_params.merge(owner: current_user))
    experiment.save!
    AuditEvent.record!(actor: current_user, target: experiment, action: "experiment.created", data: { title: experiment.title })
    render json: serialize(experiment), status: :created
  end

  def update
    experiment = Experiment.find(params[:id])
    authorize!(:update, experiment)
    experiment.update!(experiment_params)
    AuditEvent.record!(actor: current_user, target: experiment, action: "experiment.updated", data: experiment.saved_changes.except("updated_at"))
    render json: serialize(experiment)
  end

  private

  # Strong params: whitelist what a client may set. owner_id is NOT here, so
  # nobody can create an experiment "as" someone else.
  def experiment_params
    params.require(:experiment).permit(:subject_id, :title, :notes, :status, :performed_on, :task)
  end

  def median(values)
    return nil if values.empty?

    sorted = values.sort
    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
  end

  def serialize(e)
    {
      id: e.id, title: e.title, notes: e.notes, status: e.status, created_at: e.created_at,
      performed_on: e.performed_on, task: e.task, source_url: e.source_url, external_id: e.external_id,
      subject: e.subject.slice(:id, :name, :species),
      owner: e.owner.slice(:id, :name)
    }
  end
end
