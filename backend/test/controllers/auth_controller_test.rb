require "test_helper"

# Authentication
class AuthControllerTest < ActionDispatch::IntegrationTest
  setup { @user = create_user(email: "ada@lab.test", password: "correct horse") }

  test "login returns a token that authenticates later requests" do
    post "/api/login", params: { email: " ADA@lab.test ", password: "correct horse" }, as: :json
    assert_response :ok
    get "/api/me", headers: { "Authorization" => "Bearer #{json['token']}" }
    assert_response :ok
    assert_equal "ada@lab.test", json["email"]
  end

  test "wrong password and unknown email give the same answer" do
    post "/api/login", params: { email: "ada@lab.test", password: "nope" }, as: :json
    wrong_pw = [response.status, json["message"]]
    post "/api/login", params: { email: "nobody@lab.test", password: "nope" }, as: :json
    assert_equal wrong_pw, [response.status, json["message"]]
    assert_equal 401, wrong_pw.first
  end

  test "garbage token is rejected" do
    get "/api/me", headers: { "Authorization" => "Bearer not-a-token" }
    assert_response :unauthorized
  end

  test "password digest is never serialized" do
    post "/api/login", params: { email: "ada@lab.test", password: "correct horse" }, as: :json
    assert_no_match(/password/, response.body)
  end
end
