class SubjectsController < ApplicationController
  EDITABLE = %i[name species sex born_on implanted_on notes].freeze

  # GET /api/subjects  (with experiment/electrode counts in one query, no N+1)
  def index
    subjects = Subject.order(:name).select(<<~SQL.squish)
      subjects.*,
      (SELECT count(*) FROM experiments e WHERE e.subject_id = subjects.id) AS experiment_count,
      (SELECT count(*) FROM electrodes el WHERE el.subject_id = subjects.id) AS electrode_count,
      (SELECT min(e.performed_on) FROM experiments e WHERE e.subject_id = subjects.id) AS first_session,
      (SELECT max(e.performed_on) FROM experiments e WHERE e.subject_id = subjects.id) AS last_session
    SQL
    render json: subjects.map { |s| serialize(s).merge(s.slice(:experiment_count, :electrode_count, :first_session, :last_session)) }
  end

  # GET /api/subjects/:id  includes the electrode map with each site's latest impedance and firing rate
  def show
    subject = Subject.find(params[:id])
    render json: serialize(subject).merge(
      experiment_count: subject.experiments.count,
      electrodes: electrode_map(subject),
      permissions: { update: Policy.can?(current_user, :update, subject) }
    )
  end

  def create
    subject = Subject.create!(params.expect(subject: EDITABLE))
    AuditEvent.record!(actor: current_user, target: subject, action: "subject.created", data: { name: subject.name })
    render json: serialize(subject), status: :created
  end

  def update
    subject = Subject.find(params[:id])
    authorize!(:update, subject)
    subject.update!(params.expect(subject: EDITABLE))
    AuditEvent.record!(actor: current_user, target: subject, action: "subject.updated", data: subject.saved_changes.except("updated_at"))
    render json: serialize(subject)
  end

  private

  def serialize(s) = s.slice(:id, :name, :species, :sex, :born_on, :implanted_on, :notes, :external_id)

  def electrode_map(subject)
    impedance = ImpedanceMeasurement.joins(:experiment, :electrode).where(electrodes: { subject_id: subject.id })
                                    .select("DISTINCT ON (impedance_measurements.electrode_id) impedance_measurements.electrode_id, impedance_measurements.ohms")
                                    .order(Arel.sql("impedance_measurements.electrode_id, experiments.performed_on DESC NULLS LAST"))
                                    .to_h { |m| [m.electrode_id, m.ohms] }
    latest = Recording.without_raw_data.joins(:experiment)
                      .where(kind: "threshold_crossings", status: "ready", experiments: { subject_id: subject.id })
                      .order(Arel.sql("experiments.performed_on DESC NULLS LAST")).first
    rates = (latest&.stats || []).to_h { |s| [s["channel"], s["spike_rate_hz"]] }

    subject.electrodes.map do |e|
      e.slice(:id, :channel, :array_name, :row, :col, :location)
       .merge(impedance_ohm: impedance[e.id], spike_rate_hz: rates[e.channel], rate_from_experiment_id: latest&.experiment_id)
    end
  end
end
