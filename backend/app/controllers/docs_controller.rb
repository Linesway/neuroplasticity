# GET /api/openapi.json  — the machine-readable API contract (config/openapi.yml). Public, like most API docs.
class DocsController < ApplicationController
  skip_before_action :authenticate!

  def self.spec
    @spec = nil if Rails.env.development? # pick up edits without a restart
    @spec ||= YAML.safe_load_file(Rails.root.join("config/openapi.yml"))
  end

  def openapi
    render json: self.class.spec
  end
end
