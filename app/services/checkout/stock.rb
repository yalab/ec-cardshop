module Checkout
  # Stock is only ever changed with a single conditional UPDATE, never read-then-write.
  module Stock
    def self.take!(listing_id, quantity, name)
      updated = Listing.published.where(id: listing_id).where(stock: quantity..)
        .update_all([ "stock = stock - ?, updated_at = ?", quantity, Time.current ])
      return if updated == 1

      available = Listing.published.where(id: listing_id).pick(:stock).to_i
      raise Error.new(:out_of_stock, "#{name} の在庫が足りません。（残り #{available} 点）",
                      details: [ { listing_id: listing_id, requested: quantity, available: available } ])
    end

    def self.put_back!(listing_id, quantity)
      Listing.where(id: listing_id).update_all([ "stock = stock + ?, updated_at = ?", quantity, Time.current ])
    end
  end
end
