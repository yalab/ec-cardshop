class Api::V1::OrdersController < Api::V1::BaseController
  rate_limit to: 20, within: 1.minute, only: :create, name: "orders",
             with: -> { problem(429, "rate_limited", "Too many orders. Retry after a minute.") }

  def index
    render json: shop.orders
  end

  def show
    render json: shop.order(params[:id])
  end

  def create
    order, replayed = shop.place_order(
      items: payload["items"], shipping: payload["shipping"], expected_total_yen: payload["expected_total_yen"],
      idempotency_key: request.headers["Idempotency-Key"]
    )
    response.headers["Idempotent-Replayed"] = "true" if replayed
    render json: order, status: (replayed ? :ok : :created)
  end

  def cancel
    render json: shop.cancel_order(params[:id])
  end
end
