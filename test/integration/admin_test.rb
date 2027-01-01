require "test_helper"

class AdminTest < ActionDispatch::IntegrationTest
  setup { @admin = AdminUser.create!(email_address: "admin@example.com", password: "admin-password-1") }

  test "admin pages require an admin, and a customer session is not enough" do
    sign_in_as create_user
    get admin_cards_path
    assert_redirected_to new_admin_session_path
    post admin_session_path, params: { email_address: @admin.email_address, password: "wrong" }
    assert_redirected_to new_admin_session_path
  end

  test "registers a card with an image and manages its listings" do
    sign_in_admin
    post admin_cards_path, params: { card: { game: "G", name: "新カード", set_name: "S", card_number: "1", rarity: "R",
                                             image: Rack::Test::UploadedFile.new("public/icon.png", "image/png") } }
    card = Card.last
    assert_redirected_to edit_admin_card_path(card)
    assert card.image.attached?

    post admin_card_listings_path(card), params: { listing: { condition: "S", language: "ja", finish: "foil", price_yen: 300, stock: 2, published: "1" } }
    listing = card.listings.sole
    patch admin_listing_path(listing), params: { listing: { price_yen: 400, published: "0" }, stock_delta: "3" }
    assert_equal [ 400, 5, false ], listing.reload.values_at(:price_yen, :stock, :published)

    patch admin_listing_path(listing), params: { listing: { price_yen: 400 }, stock_delta: "-99" }
    assert_equal 5, listing.reload.stock

    get edit_admin_card_path(card)
    assert_response :success
    delete admin_card_path(card)
    assert_not Card.exists?(card.id)
  end

  test "rejects non-image uploads" do
    sign_in_admin
    post admin_cards_path, params: { card: { game: "G", name: "x", set_name: "S", card_number: "1",
                                             image: Rack::Test::UploadedFile.new("public/robots.txt", "image/png") } }
    assert_response :unprocessable_entity
    assert_equal 0, Card.count
  end

  test "ordered cards cannot be deleted; orders move through their statuses" do
    sign_in_admin
    listing = create_listing
    order = place_order(create_user, listing).order

    delete admin_card_path(listing.card)
    delete admin_listing_path(listing)
    assert Listing.exists?(listing.id)

    patch admin_order_path(order), params: { status: "shipped" }
    assert_equal "pending_payment", order.reload.status
    patch admin_order_path(order), params: { status: "paid" }
    patch admin_order_path(order), params: { status: "shipped" }
    assert_equal "shipped", order.reload.status
    get admin_orders_path(status: "shipped")
    assert_select "a", order.number
    get admin_order_path(order)
    assert_response :success
  end

  test "sessions expire when idle or after a password change" do
    sign_in_admin
    travel Admin::BaseController::IDLE_TIMEOUT + 1.minute
    get admin_cards_path
    assert_redirected_to new_admin_session_path

    sign_in_admin
    @admin.update!(password: "admin-password-2")
    get admin_cards_path
    assert_redirected_to new_admin_session_path
  end

  private
    def sign_in_admin
      post admin_session_path, params: { email_address: @admin.email_address, password: "admin-password-1" }
      assert_redirected_to admin_root_path
    end
end
