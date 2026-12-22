require "test_helper"

class SearchControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @subject = create_subject(name: "Monkey N", species: "macaque")
    @experiment = create_experiment(subject: @subject, title: "Center-out finger task", performed_on: "2021-03-09")
    create_part(sku: "ASIC", name: "Neural recording ASIC")
  end

  def search(q) = get("/api/search", params: { q: }, headers: auth(@user))

  test "finds across types and returns frontend paths" do
    search("monkey")
    assert_equal ["subject", "/subjects/#{@subject.id}"], json["results"].first.values_at("type", "path")

    search("asic")
    assert_equal ["part"], json["results"].map { |r| r["type"] }
  end

  test "matches session dates" do
    search("2021-03")
    assert_equal [@experiment.id], json["results"].select { |r| r["type"] == "experiment" }.map { |r| r["id"] }
  end

  test "a number finds a recording by id" do
    rec = create_recording(experiment: @experiment)
    search("##{rec.id}")
    assert_includes json["results"].map { |r| r["path"] }, "/experiments/#{@experiment.id}#recording-#{rec.id}"
  end

  test "short or wildcard queries are safe" do
    search("a")
    assert_equal [], json["results"]
    search("%_")
    assert_response :ok
    assert_equal [], json["results"]
  end
end
