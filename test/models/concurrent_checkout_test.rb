require "test_helper"

class ConcurrentCheckoutTest < ActiveSupport::TestCase
  # Threads need to see committed rows.
  self.use_transactional_tests = false

  teardown do
    [ OrderItem, Order, Listing, Card, Session, User ].each(&:delete_all)
  end

  test "simultaneous buyers cannot oversell the last copy" do
    listing = create_listing(stock: 1)
    buyers = Array.new(4) { create_user }

    results = buyers.map do |buyer|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection { place_order(buyer, Listing.find(listing.id)) }
      rescue Checkout::Error => e
        e.code
      end
    end.map(&:value)

    assert_equal 1, results.count { _1.is_a?(Checkout::PlaceOrder::Result) }
    assert_equal 3, results.count(:out_of_stock)
    assert_equal 0, listing.reload.stock
  end
end
