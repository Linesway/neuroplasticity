class AuthController < ApplicationController
  skip_before_action :authenticate!, only: :login

  # POST /api/login { email, password } -> { token, user }
  def login
    user = User.find_by(email: params.require(:email).to_s.strip.downcase)
    if user&.authenticate(params.require(:password))
      user.regenerate_api_token if user.api_token.blank?
      render json: { token: user.api_token, user: UserJson.call(user) }
    else
      # Same message whether the email exists or not: don't leak which emails are registered.
      render_error(:unauthorized, "invalid email or password")
    end
  end

  # GET /api/me
  def me
    render json: UserJson.call(current_user)
  end

  UserJson = ->(u) { u.slice(:id, :name, :email, :role) }
end
