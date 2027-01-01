module Checkout
  # Prices a list of {listing_id, quantity} without reserving anything.
  class Quote
    Line = Data.define(:listing, :quantity) do
      def subtotal_yen = listing.price_yen * quantity
      def available? = quantity <= listing.stock
    end

    MAX_LINES = 50

    attr_reader :lines

    def initialize(items)
      quantities = normalize(items)
      listings = Listing.published.includes(:card).where(id: quantities.keys).index_by(&:id)
      missing = quantities.keys - listings.keys
      if missing.any?
        raise Error.new(:invalid_items, "販売していない商品が含まれています。", details: missing.map { { listing_id: _1 } })
      end

      @lines = quantities.sort.map { |id, quantity| Line.new(listings.fetch(id), quantity) }
    end

    def total_yen = lines.sum(&:subtotal_yen)

    def tax_yen = Order.included_tax(total_yen)

    private
      def normalize(items)
        raise Error.new(:invalid_items, "items は配列で指定してください。") unless items.nil? || items.is_a?(Array)
        raise Error.new(:empty_order, "商品が指定されていません。") if items.blank?
        raise Error.new(:invalid_items, "一度に注文できる商品は #{MAX_LINES} 種類までです。") if items.size > MAX_LINES

        quantities = items.each_with_object(Hash.new(0)) do |item, sum|
          raise Error.new(:invalid_items, "items の要素はオブジェクトで指定してください。") unless item.is_a?(Hash)

          item = item.with_indifferent_access
          id = Integer(item[:listing_id].to_s, 10, exception: false)
          quantity = Integer(item[:quantity].to_s, 10, exception: false)
          unless id&.between?(1, 2**62) && quantity&.positive?
            raise Error.new(:invalid_items, "listing_id と quantity は正の整数で指定してください。")
          end
          sum[id] += quantity
        end
        if quantities.values.any? { _1 > Listing::MAX_PER_ORDER }
          raise Error.new(:invalid_items, "1商品あたりの注文は #{Listing::MAX_PER_ORDER} 点までです。")
        end
        quantities
      end
  end
end
