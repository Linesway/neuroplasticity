# Aggregate views across sessions, computed in Postgres (jsonb + percentile_cont), not in Ruby.
#   GET /api/analytics/overview
#   GET /api/analytics/stability?subject_id=   channel health per session
#   GET /api/analytics/heatmap?subject_id=&metric=spike_rate_hz|sbp_uv|impedance_kohm
#   GET /api/analytics/behavior?subject_id=    task performance per session
class AnalyticsController < ApplicationController
  METRICS = %w[spike_rate_hz sbp_uv impedance_kohm].freeze

  def overview
    render json: {
      subjects: Subject.count,
      experiments: Experiment.count,
      sessions_with_neural_data: Recording.where(kind: "threshold_crossings", status: "ready").distinct.count(:experiment_id),
      recordings: Recording.count,
      recordings_by_status: Recording.group(:status).count,
      recordings_by_kind: Recording.group(:kind).count,
      recorded_hours: (Recording.where(kind: %w[threshold_crossings broadband]).sum(:duration_s) / 3600.0).round(2),
      trials: Trial.count,
      electrodes: Electrode.count,
      impedance_measurements: ImpedanceMeasurement.count,
      first_session: Experiment.minimum(:performed_on),
      last_session: Experiment.maximum(:performed_on)
    }
  end

  def stability
    subject = analytics_subject
    rows = query(<<~SQL, subject: subject&.id, silent: Neural::BinnedStats::SILENT_RATE_HZ)
      WITH channel AS (
        SELECT r.experiment_id, r.kind, (s->>'spike_rate_hz')::float AS rate, (s->>'mean')::float AS mean
          FROM recordings r CROSS JOIN LATERAL jsonb_array_elements(r.stats) s
         WHERE r.status = 'ready' AND r.kind IN ('threshold_crossings', 'spiking_band_power')
      ), tc AS (
        SELECT experiment_id, count(*) AS channels, count(*) FILTER (WHERE rate >= :silent) AS active_channels,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY rate) AS median_rate_hz, avg(rate) AS mean_rate_hz
          FROM channel WHERE kind = 'threshold_crossings' GROUP BY experiment_id
      ), sbp AS (
        SELECT experiment_id, percentile_cont(0.5) WITHIN GROUP (ORDER BY mean) AS median_sbp_uv
          FROM channel WHERE kind = 'spiking_band_power' GROUP BY experiment_id
      ), imp AS (
        SELECT experiment_id, percentile_cont(0.5) WITHIN GROUP (ORDER BY ohms) / 1000 AS median_impedance_kohm
          FROM impedance_measurements GROUP BY experiment_id
      )
      SELECT e.id AS experiment_id, e.performed_on AS date, tc.channels, tc.active_channels,
             round(tc.median_rate_hz::numeric, 3)::float AS median_rate_hz, round(tc.mean_rate_hz::numeric, 3)::float AS mean_rate_hz,
             round(sbp.median_sbp_uv::numeric, 3)::float AS median_sbp_uv, round(imp.median_impedance_kohm::numeric, 1)::float AS median_impedance_kohm
        FROM experiments e
        JOIN tc ON tc.experiment_id = e.id
        LEFT JOIN sbp ON sbp.experiment_id = e.id
        LEFT JOIN imp ON imp.experiment_id = e.id
       WHERE e.subject_id = :subject
       ORDER BY e.performed_on NULLS LAST, e.id
    SQL
    render json: { subject: subject&.slice(:id, :name), silent_rate_hz: Neural::BinnedStats::SILENT_RATE_HZ, sessions: rows }
  end

  def heatmap
    subject = analytics_subject
    metric = params[:metric].presence || "spike_rate_hz"
    raise BadRequest, "metric must be one of #{METRICS.join(', ')}" unless METRICS.include?(metric)

    rows = query(heatmap_sql(metric), subject: subject&.id)
    sessions = rows.map { |r| r.slice("experiment_id", "date") }.uniq
    channels = (rows.map { |r| r["channel"] }.max || -1) + 1
    grid = sessions.to_h { |s| [s["experiment_id"], Array.new(channels)] }
    rows.each { |r| grid[r["experiment_id"]][r["channel"]] = r["value"]&.round(3) }
    render json: { subject: subject&.slice(:id, :name), metric:, units: { "spike_rate_hz" => "Hz", "sbp_uv" => "µV", "impedance_kohm" => "kΩ" }[metric],
                   channels:, sessions:, values: sessions.map { |s| grid[s["experiment_id"]] } }
  end

  def behavior
    subject = analytics_subject
    rows = query(<<~SQL, subject: subject&.id)
      SELECT e.id AS experiment_id, e.performed_on AS date, count(*) AS trials,
             count(*) FILTER (WHERE (t.stop_s - t.start_s) * 1000 >= t.timeout_ms) AS timed_out,
             round(percentile_cont(0.5) WITHIN GROUP (ORDER BY t.stop_s - t.start_s)::numeric, 3)::float AS median_trial_s,
             round(percentile_cont(0.9) WITHIN GROUP (ORDER BY t.stop_s - t.start_s)::numeric, 3)::float AS p90_trial_s
        FROM experiments e JOIN trials t ON t.experiment_id = e.id
       WHERE e.subject_id = :subject
       GROUP BY e.id
       ORDER BY e.performed_on NULLS LAST, e.id
    SQL
    render json: { subject: subject&.slice(:id, :name), sessions: rows }
  end

  private

  # ?subject_id= or, by default, the subject with the most sessions.
  def analytics_subject
    return Subject.find(int_param(:subject_id)) if params[:subject_id].present?

    Subject.joins(:experiments).group(:id).order(Arel.sql("count(*) DESC"), :id).first
  end

  def query(sql, **binds)
    ApplicationRecord.connection.select_all(ApplicationRecord.sanitize_sql_array([sql, binds])).to_a
  end

  def heatmap_sql(metric)
    return <<~SQL if metric == "impedance_kohm"
      SELECT e.id AS experiment_id, e.performed_on AS date, el.channel, im.ohms / 1000 AS value
        FROM impedance_measurements im
        JOIN electrodes el ON el.id = im.electrode_id
        JOIN experiments e ON e.id = im.experiment_id
       WHERE e.subject_id = :subject
       ORDER BY e.performed_on NULLS LAST, e.id, el.channel
    SQL

    kind, field = metric == "sbp_uv" ? %w[spiking_band_power mean] : %w[threshold_crossings spike_rate_hz]
    <<~SQL
      SELECT e.id AS experiment_id, e.performed_on AS date, (s->>'channel')::int AS channel, (s->>'#{field}')::float AS value
        FROM recordings r
        JOIN experiments e ON e.id = r.experiment_id
        CROSS JOIN LATERAL jsonb_array_elements(r.stats) s
       WHERE e.subject_id = :subject AND r.kind = '#{kind}' AND r.status = 'ready'
       ORDER BY e.performed_on NULLS LAST, e.id, channel
    SQL
  end
end
