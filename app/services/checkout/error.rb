module Checkout
  # A business rule failure. +code+ is a stable machine-readable identifier exposed by the API.
  class Error < StandardError
    STATUSES = {
      empty_order: 422, invalid_items: 422, invalid_shipping: 422, invalid_request: 422,
      idempotency_key_required: 400, idempotency_key_reused: 422,
      out_of_stock: 409, price_changed: 409, invalid_state: 409, too_many_open_orders: 429
    }.freeze

    attr_reader :code, :details

    def initialize(code, message, details: nil)
      super(message)
      @code = code
      @details = details
    end

    def http_status = STATUSES.fetch(code)
  end
end
