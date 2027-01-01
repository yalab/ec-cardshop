module ShopTestHelper
  SHIPPING = { name: "山田 太郎", postal_code: "100-0001", address: "東京都千代田区千代田1-1", phone: "03-1234-5678" }.freeze

  def create_user(email: "buyer-#{SecureRandom.hex(4)}@example.com")
    User.create!(email_address: email, password: "password123")
  end

  def create_listing(price: 500, stock: 5, name: "テストドラゴン", condition: "S", published: true)
    card = Card.create!(game: "Stellar Chronicle", name: name, set_name: "テスト弾", card_number: SecureRandom.hex(4), rarity: "SR")
    card.listings.create!(condition: condition, language: "ja", finish: "normal", price_yen: price, stock: stock, published: published)
  end

  def place_order(user, listing, quantity: 1, total: listing.price_yen * quantity, key: SecureRandom.uuid, **options)
    Checkout::PlaceOrder.new(user: user, items: [ { listing_id: listing.id, quantity: quantity } ], shipping: SHIPPING,
                             expected_total_yen: total, idempotency_key: key, source: "web", **options).call
  end
end

ActiveSupport.on_load(:active_support_test_case) { include ShopTestHelper }
