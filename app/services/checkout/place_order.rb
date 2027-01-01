module Checkout
  # The single way an order gets created, whether it comes from the browser, the API or MCP.
  class PlaceOrder
    SHIPPING_FIELDS = %i[name postal_code address phone].freeze
    MAX_OPEN_ORDERS = 5

    Result = Data.define(:order, :replayed)

    def initialize(user:, items:, shipping:, expected_total_yen:, idempotency_key:, source:, api_token: nil)
      @user = user
      @items = items
      shipping = (shipping.respond_to?(:permitted?) || shipping.is_a?(Hash) ? shipping.to_h : {}).with_indifferent_access
      @shipping = SHIPPING_FIELDS.to_h { [ _1, shipping[_1].to_s.strip ] }
      @expected_total_yen = Integer(expected_total_yen.to_s, 10, exception: false)
      @idempotency_key = idempotency_key.to_s
      @source = source
      @api_token = api_token
    end

    def call
      unless @idempotency_key.length.between?(8, 200)
        raise Error.new(:idempotency_key_required, "8〜200文字の Idempotency-Key が必要です。")
      end

      # Locking the user serialises their checkouts, which makes the idempotency,
      # open-order and spending-limit checks below race-free.
      Order.transaction do
        @user.lock!
        replay || create
      end
    end

    private
      def replay
        order = @user.orders.find_by(idempotency_key: @idempotency_key)
        return unless order
        unless order.request_fingerprint == fingerprint
          raise Error.new(:idempotency_key_reused, "この Idempotency-Key は別の内容の注文で使用済みです。")
        end

        Result.new(order, true)
      end

      def create
        if @user.orders.where(status: Order::OPEN).count >= MAX_OPEN_ORDERS
          raise Error.new(:too_many_open_orders, "未完了の注文が #{MAX_OPEN_ORDERS} 件あります。支払いかキャンセルの後に注文してください。")
        end

        quote = Quote.new(@items)
        unless @expected_total_yen == quote.total_yen
          raise Error.new(:price_changed, "合計金額が変わっています。最新の金額（#{quote.total_yen}円）を確認してください。",
                          details: [ { expected_total_yen: @expected_total_yen, total_yen: quote.total_yen } ])
        end

        needs_approval = @api_token && !@api_token.auto_approves?(quote.total_yen)
        order = build_order(quote, needs_approval)
        raise Error.new(:invalid_shipping, order.errors.full_messages.to_sentence, details: order.errors.to_hash) unless order.valid?

        # Orders awaiting approval do not hold stock, so an agent cannot hoard it.
        quote.lines.each do |line|
          name = line.listing.card.name
          if !needs_approval
            Stock.take!(line.listing.id, line.quantity, name)
          elsif !line.available?
            raise Error.new(:out_of_stock, "#{name} の在庫が足りません。",
                            details: [ { listing_id: line.listing.id, requested: line.quantity, available: line.listing.stock } ])
          end
        end
        order.save!
        Result.new(order, false)
      end

      def build_order(quote, needs_approval)
        order = @user.orders.new(
          number: "#{Time.current.strftime('%Y%m%d')}-#{SecureRandom.alphanumeric(8).upcase}",
          status: needs_approval ? "awaiting_approval" : "pending_payment",
          expires_at: (needs_approval ? Order::APPROVAL_PERIOD : Order::PAYMENT_PERIOD).from_now,
          source: @source, api_token: @api_token, auto_approved: @api_token.present? && !needs_approval,
          total_yen: quote.total_yen, tax_yen: quote.tax_yen, tax_rate: Order::TAX_RATE,
          idempotency_key: @idempotency_key, request_fingerprint: fingerprint,
          **@shipping.transform_keys { :"shipping_#{_1}" }
        )
        quote.lines.each do |line|
          order.items.build(listing: line.listing, card_name: line.listing.card.name, detail: line.listing.detail,
                            unit_price_yen: line.listing.price_yen, quantity: line.quantity)
        end
        order
      end

      def fingerprint
        items = Array(@items).map { |i| i.is_a?(Hash) ? i.with_indifferent_access.values_at(:listing_id, :quantity).map(&:to_s) : [ i.to_s ] }.sort
        OpenSSL::Digest::SHA256.hexdigest([ items, @shipping, @expected_total_yen ].to_json)
      end
  end
end
