require "test_helper"

class StorefrontTest < ActionDispatch::IntegrationTest
  setup { @listing = create_listing(price: 500, stock: 5, name: "星の<竜>") }

  test "guest browses, fills a cart, registers and buys" do
    get root_path, params: { q: "星の", in_stock: "1" }
    assert_select "h2", "星の<竜>"

    get card_path(@listing.card)
    assert_select "script[type='application/ld+json']" do |scripts|
      assert_equal "500", JSON.parse(scripts.first.text)["offers"].first["price"].to_s
    end

    post cart_items_path, params: { listing_id: @listing.id, quantity: 2 }
    get cart_path
    assert_select "a", "ログインして購入手続きへ"

    get new_order_path
    assert_redirected_to new_session_path

    post registration_path, params: { user: { email_address: "new@example.com", password: "password123", password_confirmation: "password123" } }
    assert_redirected_to new_order_url
    follow_redirect!
    form = css_select("input[type=hidden]").to_h { [ _1["name"], _1["value"] ] }
    assert_equal "2:1000", "#{form['cart_snapshot'].split(':').last}:#{form['expected_total_yen']}"

    order_params = form.slice("idempotency_key", "expected_total_yen", "cart_snapshot").merge(shipping: ShopTestHelper::SHIPPING)
    2.times { post orders_path, params: order_params }

    assert_equal 1, Order.count
    assert_equal 3, @listing.reload.stock
    assert_redirected_to Order.last
    follow_redirect!
    assert_select "strong", "支払い待ち"
    get cart_path
    assert_select "p", /カートは空です/
  end

  test "guest cart merges into the account cart on login" do
    user = create_user
    user.create_cart!.add(@listing, 4)
    post cart_items_path, params: { listing_id: @listing.id, quantity: 3 }

    post session_path, params: { email_address: user.email_address, password: "password123" }

    assert_equal 5, user.cart.reload.items.sum(:quantity)
    assert_equal 1, Cart.count
  end

  test "users cannot see each other's orders" do
    order = place_order(create_user, @listing).order
    sign_in_as create_user

    get order_path(order)
    assert_response :not_found
  end

  test "issuing a token requires the password and shows it once" do
    sign_in_as create_user

    post api_tokens_path, params: { api_token: { name: "agent", order_limit_yen: 0, daily_limit_yen: 0 }, password: "wrong" }
    assert_response :unprocessable_entity
    post api_tokens_path, params: { api_token: { name: "agent", order_limit_yen: 0, daily_limit_yen: 0 }, password: "password123" }
    plaintext = css_select("#token").text
    assert_equal ApiToken.last, ApiToken.authenticate(plaintext)
    get api_tokens_path
    assert_not_includes response.body, plaintext
  end

  test "direct uploads are disabled" do
    post "/rails/active_storage/direct_uploads", params: { blob: { filename: "x", byte_size: 1, checksum: "x", content_type: "text/plain" } }
    assert_response :not_found
  end
end
