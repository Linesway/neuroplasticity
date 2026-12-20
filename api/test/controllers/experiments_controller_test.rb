require "test_helper"

# REST API: filtering, pagination, N+1, strong params, errors
class ExperimentsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = create_user }

  test "index requires auth" do
    get "/api/experiments"
    assert_response :unauthorized
  end

  test "index paginates with meta" do
    3.times { create_experiment }
    get "/api/experiments", params: { per_page: 2, page: 2 }, headers: auth(@user)
    assert_response :ok
    assert_equal 1, json["data"].size
    assert_equal({ "page" => 2, "per_page" => 2, "total" => 3 }, json["meta"])
  end

  test "index filters by status and search and mine" do
    hit = create_experiment(owner: @user, status: "running", title: "Motor cortex mapping")
    create_experiment(status: "running", title: "Motor cortex mapping")
    create_experiment(owner: @user, status: "planned", title: "Motor cortex mapping")
    get "/api/experiments", params: { status: "running", q: "motor", mine: "1" }, headers: auth(@user)
    assert_equal [hit.id], json["data"].map { |e| e["id"] }
  end

  test "index embeds subject and owner without N+1 queries" do
    5.times { create_experiment }
    # The number of queries must NOT grow with the number of rows:
    # auth user + count + experiments + subjects + owners = 5, for 5 rows or 5,000.
    assert_queries_count(5) { get "/api/experiments", headers: auth(@user) }
    assert_equal 5, json["data"].size
    assert json["data"].first["subject"]["name"]
    assert json["data"].first["owner"]["name"]
  end

  test "bad pagination params are a 400, not a 500" do
    get "/api/experiments", params: { per_page: "lots" }, headers: auth(@user)
    assert_response :bad_request
    get "/api/experiments", params: { per_page: 10_000 }, headers: auth(@user)
    assert_response :bad_request
  end

  test "create sets owner to current user and ignores owner_id param" do
    other = create_user
    subject = create_subject
    post "/api/experiments", params: { experiment: { title: "New", subject_id: subject.id, owner_id: other.id } },
                             headers: auth(@user), as: :json
    assert_response :created
    assert_equal @user.id, Experiment.find(json["id"]).owner_id
  end

  test "create with invalid data returns 422 with field errors" do
    post "/api/experiments", params: { experiment: { title: "", subject_id: create_subject.id } }, headers: auth(@user), as: :json
    assert_response :unprocessable_entity
    assert_equal "validation failed", json["message"]
    assert json["details"]["title"].any?
  end

  test "missing root key is a 400" do
    post "/api/experiments", params: {}, headers: auth(@user), as: :json
    assert_response :bad_request
  end

  test "flat JSON bodies work too, thanks to ParamsWrapper" do
    # Rails copies top-level JSON keys that match model attributes into
    # params[:experiment].
    post "/api/experiments", params: { title: "Flat", subject_id: create_subject.id }, headers: auth(@user), as: :json
    assert_response :created
  end

  test "show 404s cleanly" do
    get "/api/experiments/999999", headers: auth(@user)
    assert_response :not_found
    assert_equal "not_found", json["error"]
  end
end
