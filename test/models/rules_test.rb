require "test_helper"

class RulesTest < ActiveSupport::TestCase
  setup do
    @listing = create_listing(price: 500, stock: 100)
    @user = create_user
  end

  test "card requires its identifying fields and a unique printing" do
    card = Card.new
    assert_not card.valid?
    assert_equal %i[card_number game name set_name], card.errors.attribute_names.sort

    duplicate = @listing.card.dup
    assert_not duplicate.valid?
    assert duplicate.errors.added?(:card_number, :taken, value: duplicate.card_number)
    duplicate.rarity = "UR"
    assert duplicate.valid?
  end

  test "images up to 5MB are accepted" do
    card = @listing.card
    assert card.tap { attach_png(_1, Card::MAX_IMAGE_SIZE) }.valid?
    assert_not card.tap { attach_png(_1, Card::MAX_IMAGE_SIZE + 1) }.valid?
    card.image.attach(io: StringIO.new("plain text"), filename: "a.png", content_type: "image/png")
    assert_includes card.errors[:image].join, "PNG"
  end

  test "published listings are ordered by condition then price" do
    card = @listing.card
    b = card.listings.create!(condition: "B", price_yen: 100, stock: 1)
    foil = card.listings.create!(condition: "S", finish: "foil", price_yen: 900, stock: 1)
    card.listings.create!(condition: "A", price_yen: 100, stock: 1, published: false)

    assert_equal [ @listing, foil, b ], card.reload.published_listings
  end

  test "cart merge reports whether anything was reduced" do
    cart = @user.create_cart!
    assert_equal false, cart.merge!(nil)
    assert_equal false, cart.merge!(cart)
    assert Cart.exists?(cart.id)

    cart.add(@listing, 4)
    assert_equal false, cart.merge!(guest_cart(6))
    assert_equal 10, cart.items.sum(&:quantity)
    assert_equal true, cart.merge!(guest_cart(1))
  end

  test "cart reflects changes immediately and drops emptied lines" do
    cart = @user.create_cart!
    assert_empty cart.items.to_a
    cart.set_quantity(@listing, 2)
    assert_equal 1000, cart.total_yen
    cart.set_quantity(@listing, 0)
    assert_empty cart.items.to_a
  end

  test "order line subtotal" do
    order = place_order(@user, @listing, quantity: 3).order
    assert_equal 1500, order.items.first.subtotal_yen
  end

  test "approval is refused once expired, already done, or after a price change" do
    expired = waiting_order
    travel Order::APPROVAL_PERIOD + 1.minute
    assert_code(:invalid_state) { expired.approve! }
    travel_back

    approved = waiting_order
    approved.approve!
    assert_code(:invalid_state) { approved.approve! }

    repriced = waiting_order
    @listing.update!(price_yen: 600)
    assert_code(:price_changed) { repriced.approve! }
    assert_equal 99, @listing.reload.stock
  end

  test "token limits are inclusive and cancelled orders do not count" do
    token = @user.api_tokens.create!(name: "a", order_limit_yen: 500, daily_limit_yen: 500)
    assert_not token.auto_approves?(501)
    assert token.auto_approves?(500)
    order = place_order(@user, @listing, api_token: token).order
    assert order.auto_approved
    assert_not token.auto_approves?(500)
    order.cancel!
    assert token.auto_approves?(500)
  end

  test "web orders are never marked auto approved" do
    assert_equal false, place_order(@user, @listing).order.auto_approved
  end

  test "token authentication records use at most once a minute" do
    token = @user.api_tokens.create!(name: "a")
    assert_nil ApiToken.authenticate(nil)
    freeze_time
    ApiToken.authenticate(token.plaintext)
    first = token.reload.last_used_at
    assert_equal Time.current, first

    travel 1.minute
    ApiToken.authenticate(token.plaintext)
    assert_equal first, token.reload.last_used_at
    travel 1.second
    ApiToken.authenticate(token.plaintext)
    assert_equal Time.current, token.reload.last_used_at
  end

  test "quote boundaries" do
    assert_equal 5000, quote([ line(10) ]).total_yen
    assert_code(:invalid_items) { quote([ line(11) ]) }
    assert_code(:invalid_items) { quote([ line(0) ]) }
    assert_code(:invalid_items) { quote([ { "listing_id" => "x", "quantity" => 1 } ]) }
    assert_code(:invalid_items) { quote([ { "listing_id" => @listing.id, "quantity" => "x" } ]) }
    assert_code(:invalid_items) { quote([ { "listing_id" => 0, "quantity" => 1 } ]) }
    assert_code(:invalid_items) { quote("items") }
    assert_code(:empty_order) { quote([]) }
    assert_code(:empty_order) { quote(nil) }

    # 50 lines pass the size check (and then fail on the unknown id); 51 do not get that far.
    assert_match "販売していない", assert_raises(Checkout::Error) { quote(Array.new(50) { line(1, id: _1 + 10**9) }) }.message
    assert_match "50 種類", assert_raises(Checkout::Error) { quote(Array.new(51) { line(1, id: _1 + 10**9) }) }.message

    @listing.update!(stock: 2)
    assert quote([ line(2) ]).lines.first.available?
    assert_not quote([ line(3) ]).lines.first.available?
  end

  test "a non-numeric total is a price mismatch, and errors keep their message" do
    error = assert_raises(Checkout::Error) { place_order(@user, @listing, total: "abc") }
    assert_equal :price_changed, error.code
    assert_match "合計金額が変わっています", error.message
  end

  private
    def attach_png(card, size)
      png = File.binread(Rails.root.join("public/icon.png"))
      card.image.attach(io: StringIO.new(png.ljust(size, "\0")), filename: "a.png", content_type: "image/png")
    end

    def guest_cart(quantity)
      Cart.create!.tap { _1.add(@listing, quantity) }
    end

    def waiting_order
      token = @user.api_tokens.create!(name: "a")
      place_order(@user, @listing, api_token: token).order
    end

    def line(quantity, id: @listing.id) = { "listing_id" => id, "quantity" => quantity }

    def quote(items) = Checkout::Quote.new(items)

    def assert_code(code, &block)
      assert_equal code, assert_raises(Checkout::Error, &block).code
    end
end
