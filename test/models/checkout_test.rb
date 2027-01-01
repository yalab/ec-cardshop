require "test_helper"

class CheckoutTest < ActiveSupport::TestCase
  setup do
    @user = create_user
    @listing = create_listing(price: 500, stock: 5)
  end

  test "placing an order takes stock and records tax-inclusive totals" do
    order = place_order(@user, @listing, quantity: 3).order

    assert_equal [ "pending_payment", 1500, 136 ], [ order.status, order.total_yen, order.tax_yen ]
    assert_equal 2, @listing.reload.stock
  end

  test "same idempotency key replays, different content is rejected" do
    first = place_order(@user, @listing, key: "key-00000001")
    again = place_order(@user, @listing, key: "key-00000001")

    assert again.replayed
    assert_equal first.order, again.order
    assert_equal 4, @listing.reload.stock
    assert_checkout_error(:idempotency_key_reused) { place_order(@user, @listing, quantity: 2, key: "key-00000001") }
  end

  test "rejects insufficient stock, stale totals and unpublished listings" do
    assert_checkout_error(:out_of_stock) { place_order(@user, @listing, quantity: 6) }
    assert_checkout_error(:price_changed) { place_order(@user, @listing, total: 1) }
    assert_checkout_error(:invalid_items) { place_order(@user, @listing, quantity: 11) }
    @listing.update!(published: false)
    assert_checkout_error(:invalid_items) { place_order(@user, @listing) }
    assert_equal 0, Order.count
    assert_equal 5, @listing.reload.stock
  end

  test "cancelling returns stock once" do
    order = place_order(@user, @listing, quantity: 2).order
    order.cancel!

    assert_equal 5, @listing.reload.stock
    assert_checkout_error(:invalid_state) { order.cancel! }
    assert_equal 5, @listing.reload.stock
  end

  test "token orders over the limit wait for approval without holding stock" do
    token = @user.api_tokens.create!(name: "agent", order_limit_yen: 1000, daily_limit_yen: 1500)

    assert_equal "pending_payment", place_order(@user, @listing, quantity: 2, api_token: token).order.status
    # 1000 already spent today, so another 1000 exceeds the daily limit.
    waiting = place_order(@user, @listing, quantity: 2, api_token: token).order
    assert_equal "awaiting_approval", waiting.status
    assert_equal 3, @listing.reload.stock

    waiting.approve!
    assert_equal 1, @listing.reload.stock
  end

  test "limits the number of open orders" do
    @listing.update!(stock: 100)
    Checkout::PlaceOrder::MAX_OPEN_ORDERS.times { place_order(@user, @listing) }

    assert_checkout_error(:too_many_open_orders) { place_order(@user, @listing) }
  end

  test "expired unpaid orders are cancelled and restocked" do
    order = place_order(@user, @listing).order
    travel Order::PAYMENT_PERIOD + 1.minute
    ExpireOrdersJob.perform_now

    assert_equal "cancelled", order.reload.status
    assert_equal 5, @listing.reload.stock
  end

  private
    def assert_checkout_error(code, &block)
      assert_equal code, assert_raises(Checkout::Error, &block).code
    end
end
