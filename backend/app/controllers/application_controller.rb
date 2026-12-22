class ApplicationController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  class BadRequest < StandardError; end
  class Forbidden < StandardError; end
  class Conflict < StandardError; end

  before_action :authenticate!

  # One consistent error shape for the whole API: { error:, message:, details? }
  rescue_from(ActiveRecord::RecordNotFound) { |e| render_error(:not_found, e.message) }
  rescue_from(ActiveRecord::RecordInvalid) { |e| render_error(:unprocessable_entity, "validation failed", details: e.record.errors.to_hash(true)) }
  rescue_from(ActionController::ParameterMissing, BadRequest) { |e| render_error(:bad_request, e.message) }
  rescue_from(Forbidden) { |e| render_error(:forbidden, e.message) }
  rescue_from(Conflict) { |e| render_error(:conflict, e.message) }

  attr_reader :current_user

  private

  # Expects header:  Authorization: Bearer <api_token>
  def authenticate!
    @current_user = authenticate_with_http_token { |token, _opts| User.find_by(api_token: token) }
    render_error(:unauthorized, "missing or invalid API token") unless @current_user
  end

  def authorize!(action, record)
    raise Forbidden, "#{current_user.role} may not #{action} #{record.class.name}" unless Policy.can?(current_user, action, record)
  end

  def render_error(status, message, details: nil)
    body = { error: status.to_s, message: }
    body[:details] = details if details
    render json: body, status:
  end

  # Typed query-param helpers: bad input => 400, not a 500 from Integer("abc").
  def int_param(key, default: nil, range: nil)
    raw = params[key]
    return default if raw.blank?

    value = Integer(raw, 10)
    raise BadRequest, "#{key} must be in #{range}" if range && !range.cover?(value)

    value
  rescue ArgumentError, TypeError
    raise BadRequest, "#{key} must be an integer"
  end

  def float_param(key, default: nil)
    raw = params[key]
    raw.blank? ? default : Float(raw)
  rescue ArgumentError, TypeError
    raise BadRequest, "#{key} must be a number"
  end

  def time_param(key, default: nil)
    raw = params[key]
    raw.blank? ? default : Time.iso8601(raw)
  rescue ArgumentError
    raise BadRequest, "#{key} must be an ISO8601 timestamp"
  end
end
