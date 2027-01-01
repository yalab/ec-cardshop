require "test_helper"

class BehaviourTest < ActionDispatch::IntegrationTest
  setup do
    @listing = create_listing(price: 500, stock: 5)
    @user = create_user
  end

  test "cart quantities can be changed and removed, with a notice when reduced" do
    post cart_items_path, params: { listing_id: @listing.id, quantity: 1 }
    item = CartItem.last

    patch cart_item_path(item), params: { quantity: 5 }
    assert_equal 5, item.reload.quantity
    assert_nil flash[:alert]
    patch cart_item_path(item), params: { quantity: 9 }
    assert_match "5", flash[:alert]
    delete cart_item_path(item)
    assert_redirected_to cart_path
    assert_not CartItem.exists?(item.id)
  end

  test "an out of stock listing cannot be added" do
    @listing.update!(stock: 0)
    post cart_items_path, params: { listing_id: @listing.id, quantity: 1 }
    assert_redirected_to card_path(@listing.card_id)
    assert_equal 0, Cart.count
  end

  test "checkout failures redisplay the form with what was typed" do
    sign_in_as @user
    post cart_items_path, params: { listing_id: @listing.id, quantity: 1 }
    post orders_path, params: { cart_snapshot: "#{@listing.id}:1", expected_total_yen: 500, idempotency_key: "web-key-0001",
                                shipping: ShopTestHelper::SHIPPING.merge(phone: "x") }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /電話番号/
    assert_select "input[name='shipping[name]'][value=?]", ShopTestHelper::SHIPPING[:name]
    assert_select "input[name=idempotency_key][value=?]", "web-key-0001"

    CartItem.delete_all
    post orders_path, params: { cart_snapshot: "", expected_total_yen: 0, idempotency_key: "web-key-0002", shipping: ShopTestHelper::SHIPPING }
    assert_redirected_to cart_path
  end

  test "the previous address is suggested, and customers can cancel" do
    order = place_order(@user, @listing).order
    sign_in_as @user
    post cart_items_path, params: { listing_id: @listing.id, quantity: 1 }
    get new_order_path
    assert_select "input[name='shipping[address]'][value=?]", ShopTestHelper::SHIPPING[:address]

    post cancel_order_path(order)
    assert_equal "cancelled", order.reload.status
    post approve_order_path(order)
    assert_match "承認できません", flash[:alert]
  end

  test "logging out ends the session and the cookie is protected" do
    post session_path, params: { email_address: @user.email_address, password: "password123" }
    assert_match(/session_id=.*httponly/i, Array(response.headers["set-cookie"]).join("\n"))
    stolen = cookies[:session_id]
    delete session_path
    assert_predicate cookies[:session_id], :blank?
    cookies[:session_id] = stolen
    get orders_path
    assert_redirected_to new_session_path
  end

  test "password reset signs out every session" do
    @user.sessions.create!
    put password_path(@user.password_reset_token), params: { password: "new-password", password_confirmation: "new-password" }
    assert_empty @user.sessions.reload
  end

  test "revoking a token" do
    sign_in_as @user
    token = @user.api_tokens.create!(name: "a")
    delete api_token_path(token)
    assert_not token.reload.active?
  end

  test "token page forbids caching when it shows the secret" do
    sign_in_as @user
    post api_tokens_path, params: { api_token: { name: "a", order_limit_yen: 0, daily_limit_yen: 0 }, password: "password123" }
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "admin sign in failure, activity extends the session, and logout" do
    AdminUser.create!(email_address: "admin@example.com", password: "admin-password-1")
    post admin_session_path, params: { email_address: "admin@example.com", password: "nope" }
    assert_equal "メールアドレスかパスワードが違います。", flash[:alert]

    post admin_session_path, params: { email_address: "admin@example.com", password: "admin-password-1" }
    2.times do
      travel Admin::BaseController::IDLE_TIMEOUT - 1.minute
      get admin_cards_path
      assert_response :success
    end
    delete admin_session_path
    get admin_cards_path
    assert_redirected_to new_admin_session_path
  end

  test "admin can cancel an order and unknown actions are rejected" do
    AdminUser.create!(email_address: "admin@example.com", password: "admin-password-1")
    post admin_session_path, params: { email_address: "admin@example.com", password: "admin-password-1" }
    order = place_order(@user, @listing).order
    patch admin_order_path(order), params: { status: "destroy" }
    assert_response :bad_request
    patch admin_order_path(order), params: { status: "cancelled" }
    assert_equal "cancelled", order.reload.status
  end

  test "structured data describes condition and description" do
    used = @listing.card.listings.create!(condition: "B", price_yen: 100, stock: 0)
    get card_path(@listing.card)
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    offers = data["offers"].index_by { _1["sku"] }
    assert_equal "https://schema.org/NewCondition", offers[@listing.id.to_s]["itemCondition"]
    assert_equal "https://schema.org/UsedCondition", offers[used.id.to_s]["itemCondition"]
    assert_equal "テスト弾 #{@listing.card.card_number} SR", data["description"]
    assert_not data.key?("image")

    @listing.card.update!(description: "強いカード")
    @listing.card.image.attach(io: File.open("public/icon.png"), filename: "a.png", content_type: "image/png")
    get card_path(@listing.card)
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    assert_equal "強いカード", data["description"]
    assert data["image"].present?
  end

  test "public documents are cacheable" do
    [ llms_path, api_v1_openapi_path ].each do |path|
      get path
      assert_equal "max-age=300, public", response.headers["Cache-Control"]
    end
  end

  test "API rejects a token under another scheme and says how to authenticate" do
    token = @user.api_tokens.create!(name: "a")
    get api_v1_orders_path, headers: { "Authorization" => "Basic #{token.plaintext}" }
    assert_response :unauthorized
    assert_equal %(Bearer realm="api"), response.headers["WWW-Authenticate"]
    post "/mcp", headers: { "Authorization" => "Bearer ecs_bad" }
    assert_equal %(Bearer realm="mcp"), response.headers["WWW-Authenticate"]
  end

  test "MCP answers with plain JSON and marks which tools only read" do
    headers = { "Accept" => "application/json, text/event-stream" }
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }, as: :json, headers: headers
    assert_equal "application/json", response.media_type
    hints = response.parsed_body.dig("result", "tools").to_h { [ _1["name"], _1["annotations"].values_at("readOnlyHint", "destructiveHint") ] }
    assert_equal [ true, false ], hints["search_cards"]
    assert_equal [ false, false ], hints["place_order"]

    post "/mcp", params: { jsonrpc: "2.0", method: "notifications/initialized" }, as: :json, headers: headers
    assert_response :accepted
    get "/mcp", headers: headers
    assert_response :method_not_allowed
  end
end
