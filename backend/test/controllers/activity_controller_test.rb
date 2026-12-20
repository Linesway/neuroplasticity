require "test_helper"

# Keyset pagination over the audit log
class ActivityControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @exp = create_experiment(owner: @user)
    7.times { |i| AuditEvent.record!(actor: @user, target: @exp, action: "note.#{i}") }
  end

  test "pages newest-first with a cursor until exhausted" do
    seen = []
    cursor = nil
    loop do
      get "/api/activity", params: { limit: 3, before: cursor }.compact, headers: auth(@user)
      seen.concat(json["data"].map { |e| e["action"] })
      cursor = json["next_cursor"]
      break unless cursor
    end
    assert_equal (0..6).map { |i| "note.#{i}" }.reverse, seen
  end

  test "new events arriving mid-scroll don't cause duplicates" do
    get "/api/activity", params: { limit: 3 }, headers: auth(@user)
    first_page = json["data"].map { |e| e["id"] }
    cursor = json["next_cursor"]
    AuditEvent.record!(actor: @user, target: @exp, action: "late.arrival")
    get "/api/activity", params: { limit: 3, before: cursor }, headers: auth(@user)
    assert_empty first_page & json["data"].map { |e| e["id"] }
  end

  test "filters by target" do
    other = create_experiment
    AuditEvent.record!(actor: @user, target: other, action: "elsewhere")
    get "/api/activity", params: { target_type: "Experiment", target_id: other.id }, headers: auth(@user)
    assert_equal ["elsewhere"], json["data"].map { |e| e["action"] }
  end
end
