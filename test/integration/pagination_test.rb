require "test_helper"

class PaginationTest < ActionDispatch::IntegrationTest
  test "storefront and API split cards into pages" do
    24.times { |i| create_listing(name: format("カード%02d", i)) }

    assert_page(shown: 24, has_next: false)
    create_listing(name: "カード24")
    assert_page(shown: 24, has_next: true)

    get root_path(page: 2)
    assert_select "h2", count: 1, text: "カード24"
    assert_select "a", "← 前へ"
    get api_v1_cards_path(page: 2)
    assert_equal [ [ "カード24" ], 2, false ], [ response.parsed_body["cards"].map { _1["name"] }, response.parsed_body["page"], response.parsed_body["has_next"] ]
  end

  test "admin lists split into pages" do
    AdminUser.create!(email_address: "admin@example.com", password: "admin-password-1")
    post admin_session_path, params: { email_address: "admin@example.com", password: "admin-password-1" }
    user = create_user
    now = Time.current
    insert_cards(0...50)
    insert_orders(user, 0...50, now)

    get admin_cards_path
    assert_select "main li", 50
    assert_select "a", { text: "次へ →", count: 0 }
    get admin_orders_path
    assert_select "main li", 50
    assert_select "a", { text: "次へ →", count: 0 }

    insert_cards(50..50)
    insert_orders(user, 50..50, now - 1.day)

    get admin_cards_path
    assert_select "main li", 50
    assert_select "a", "次へ →"
    get admin_cards_path(page: 2)
    assert_select "main li", 1
    get admin_orders_path(page: 2)
    assert_select "main li", 1
    assert_select "a", "ORDER-50"
    assert_select "a", "← 前へ"
    get admin_orders_path
    assert_select "main li", 50
    assert_select "a", "次へ →"

    get admin_cards_path(q: "card-07")
    assert_select "main li", 1
  end

  private
    def assert_page(shown:, has_next:)
      get root_path
      assert_select "h2", count: shown
      assert_select "a", { text: "次へ →", count: has_next ? 1 : 0 }
      get api_v1_cards_path
      assert_equal [ shown, has_next ], [ response.parsed_body["cards"].size, response.parsed_body["has_next"] ]
    end

    def insert_cards(range)
      Card.insert_all!(range.map { { game: "G", name: format("card-%02d", _1), set_name: "S", card_number: _1.to_s } })
    end

    def insert_orders(user, range, created_at)
      Order.insert_all!(range.map do |i|
        { user_id: user.id, number: "ORDER-#{i}", status: "paid", source: "web", total_yen: 1, tax_yen: 0, tax_rate: 10,
          shipping_name: "a", shipping_postal_code: "1000001", shipping_address: "a", shipping_phone: "0312345678",
          idempotency_key: "key-#{i}", request_fingerprint: "x", created_at: created_at }
      end)
    end
end
