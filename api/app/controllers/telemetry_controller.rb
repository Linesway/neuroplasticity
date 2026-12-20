class TelemetryController < ApplicationController
  # POST /api/telemetry { readings: [{device_id, metric, value, recorded_at}, ...] }
  def ingest
    readings = params.require(:readings)
    raise BadRequest, "readings must be an array" unless readings.is_a?(Array)

    count = TelemetryReading.ingest!(readings.map { |r| r.permit(:device_id, :metric, :value, :recorded_at).to_h })
    render json: { ingested: count }, status: :created
  rescue TelemetryReading::InvalidBatch => e
    render_error(:unprocessable_entity, e.message, details: e.errors)
  end

  # GET /api/telemetry/aggregate?device_id=&metric=&from=&to=&bucket=hour
  def aggregate
    to = time_param(:to, default: Time.current)
    from = time_param(:from, default: to - 24.hours)
    bucket = params.fetch(:bucket, "hour")
    raise BadRequest, "bucket must be one of #{TelemetryReading::BUCKETS.join(', ')}" unless TelemetryReading::BUCKETS.include?(bucket)

    render json: TelemetryReading.aggregate(device_id: params.require(:device_id), metric: params.require(:metric), from:, to:, bucket:)
  end

  # GET /api/telemetry/series -> which (device, metric) pairs exist
  def series
    render json: TelemetryReading.distinct.order(:device_id, :metric).pluck(:device_id, :metric).map { |d, m| { device_id: d, metric: m } }
  end
end
