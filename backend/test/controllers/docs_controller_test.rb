require "test_helper"

class DocsControllerTest < ActionDispatch::IntegrationTest
  test "spec is public JSON" do
    get "/api/openapi.json"
    assert_response :ok
    assert_equal "3.1.0", json["openapi"]
  end

  # The docs can't silently drift from the routes: adding an endpoint without documenting it fails CI.
  test "every API route is documented" do
    spec = DocsController.spec["paths"]
    routes = Rails.application.routes.routes.filter_map do |r|
      path = r.path.spec.to_s.delete_suffix("(.:format)")
      next unless path.start_with?("/api/")
      next if r.verb == "PUT" # Rails maps PUT to the same action as the documented PATCH

      [r.verb.downcase, path.delete_prefix("/api").gsub(/:(\w+)/, '{\1}')]
    end
    missing = routes.reject { |verb, path| spec.dig(path, verb) }
    assert_empty missing, "undocumented routes: #{missing.map { |v, p| "#{v.upcase} #{p}" }.join(', ')}"
  end
end
