require "test_helper"

class ApiTest < ActionDispatch::IntegrationTest
  SPEC = JSONSchemer.openapi(YAML.load_file(Rails.root.join("config/openapi.yaml")))

  setup do
    @listing = create_listing(price: 500, stock: 5, name: "星の竜")
    @user = create_user
    @token = @user.api_tokens.create!(name: "agent", order_limit_yen: 1000, daily_limit_yen: 5000)
  end

  test "browse and quote without a token" do
    get api_v1_cards_path, params: { q: "星", in_stock: "true", max_price: 500, condition: "S" }
    assert_matches "CardList"
    assert_equal [ @listing.id ], response.parsed_body["cards"].flat_map { _1["listings"] }.map { _1["listing_id"] }

    get api_v1_card_path(@listing.card)
    assert_matches "Card"

    post api_v1_quote_path, params: { items: [ { listing_id: @listing.id, quantity: 2 } ] }, as: :json
    assert_matches "Quote"
    assert_equal 1000, response.parsed_body["total_yen"]
  end

  test "ordering requires a valid, unrevoked, unexpired token" do
    order
    assert_problem 401, "unauthorized"
    order(token: "ecs_nope")
    assert_problem 401, "unauthorized"
    @token.revoke!
    order(token: @token.plaintext)
    assert_problem 401, "unauthorized"

    expired = @user.api_tokens.create!(name: "old", expires_at: 1.minute.ago)
    order(token: expired.plaintext)
    assert_problem 401, "unauthorized"
    assert_equal 0, Order.count
  end

  test "places an order once per idempotency key without exposing the address" do
    order(token: @token.plaintext, key: "agent-key-1")
    assert_response :created
    assert_matches "Order"
    number = response.parsed_body["number"]
    assert_not_includes response.body, ShopTestHelper::SHIPPING[:address]

    order(token: @token.plaintext, key: "agent-key-1")
    assert_response :ok
    assert_equal [ "true", number ], [ response.headers["Idempotent-Replayed"], response.parsed_body["number"] ]
    assert_equal 4, @listing.reload.stock

    get api_v1_orders_path, headers: auth
    assert_equal [ number ], response.parsed_body["orders"].map { _1["number"] }
    post cancel_api_v1_order_path(number), headers: auth
    assert_equal "cancelled", response.parsed_body["status"]
    assert_equal 5, @listing.reload.stock
  end

  test "over the spending limit the human approves in the browser" do
    order(token: @token.plaintext, quantity: 3)
    assert_response :created
    assert_matches "Order"
    assert_equal "awaiting_approval", response.parsed_body["status"]
    assert_equal 5, @listing.reload.stock
    approval_url = response.parsed_body["approval_url"]

    sign_in_as @user
    get approval_url
    assert_select "button", "この内容で注文を承認する"
    post approve_order_path(Order.last)
    assert_equal "pending_payment", Order.last.status
    assert_equal 2, @listing.reload.stock
  end

  test "reports machine readable errors" do
    order(token: @token.plaintext, total: 1)
    assert_problem 409, "price_changed"
    order(token: @token.plaintext, key: "")
    assert_problem 400, "idempotency_key_required"
    order(token: @token.plaintext, shipping: { name: "x" })
    assert_problem 422, "invalid_shipping"
    order(token: @token.plaintext, shipping: "nope")
    assert_problem 422, "invalid_shipping"
    post api_v1_quote_path, params: { items: [ "x" ] }, as: :json
    assert_problem 422, "invalid_items"
    post api_v1_quote_path, params: "{", headers: { "Content-Type" => "application/json" }
    assert_problem 400, "invalid_json"
    get api_v1_card_path(0)
    assert_problem 404, "not_found"
    assert_equal 5, @listing.reload.stock
  end

  test "a token cannot read other orders" do
    web_order = place_order(@user, @listing).order
    get api_v1_order_path(web_order.number), headers: auth
    assert_problem 404, "not_found"
  end

  test "discovery documents" do
    get llms_path
    assert_includes response.body, api_v1_orders_url
    get api_v1_openapi_path
    assert_includes response.body, "openapi: 3.1.0"
    assert SPEC.valid?
    get sitemap_path
    assert_includes response.body, card_url(@listing.card)
  end

  private
    def auth(token = @token.plaintext) = { "Authorization" => "Bearer #{token}" }

    def order(token: nil, quantity: 1, total: 500 * quantity, key: SecureRandom.uuid, shipping: ShopTestHelper::SHIPPING)
      headers = { "Idempotency-Key" => key }
      headers.merge!(auth(token)) if token
      post api_v1_orders_path, headers: headers, as: :json,
           params: { items: [ { listing_id: @listing.id, quantity: quantity } ], expected_total_yen: total, shipping: shipping }
    end

    def assert_matches(name)
      errors = SPEC.schema(name).validate(response.parsed_body).map { _1["error"] }
      assert_empty errors
    end

    def assert_problem(status, code)
      assert_equal [ status, code ], [ response.status, response.parsed_body["code"] ]
      assert_equal "application/problem+json", response.media_type
      assert_matches "Problem"
    end
end
