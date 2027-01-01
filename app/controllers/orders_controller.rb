class OrdersController < ApplicationController
  before_action :set_order, only: %i[show approve cancel]

  def index
    @orders = Current.user.orders.includes(:items).order(created_at: :desc).limit(100)
  end

  def show
  end

  def new
    prepare_checkout
    redirect_to cart_path, alert: "カートは空です。" if @items.empty?
  end

  def create
    result = Checkout::PlaceOrder.new(
      user: Current.user, items: cart_lines(params[:cart_snapshot]), shipping: params.fetch(:shipping, {}).permit(*Checkout::PlaceOrder::SHIPPING_FIELDS),
      expected_total_yen: params[:expected_total_yen], idempotency_key: params[:idempotency_key], source: "web"
    ).call
    current_cart.items.destroy_all unless result.replayed
    redirect_to result.order, notice: "ご注文を受け付けました。", status: :see_other
  rescue Checkout::Error => e
    prepare_checkout
    return redirect_to cart_path, alert: e.message if @items.empty?

    flash.now[:alert] = e.message
    render :new, status: :unprocessable_entity
  end

  def approve
    @order.approve!
    redirect_to @order, notice: "注文を確定しました。", status: :see_other
  rescue Checkout::Error => e
    redirect_to @order, alert: e.message, status: :see_other
  end

  def cancel
    @order.cancel!(from: Order::OPEN)
    redirect_to @order, notice: "注文をキャンセルしました。", status: :see_other
  rescue Checkout::Error => e
    redirect_to @order, alert: e.message, status: :see_other
  end

  private
    def set_order
      @order = Current.user.orders.find_by!(number: params[:id])
    end

    def prepare_checkout
      @items = current_cart.items.includes(listing: :card).to_a
      @total = current_cart.total_yen
      @snapshot = @items.map { "#{_1.listing_id}:#{_1.quantity}" }.join(",")
      previous = Current.user.orders.order(:created_at).last
      @shipping = Checkout::PlaceOrder::SHIPPING_FIELDS.to_h do |field|
        [ field, params.dig(:shipping, field) || previous&.public_send("shipping_#{field}") ]
      end
    end

    # The lines come from the confirmation form rather than the live cart, so that a
    # double submit replays the same order and a cart edited in another tab is not
    # silently ordered.
    def cart_lines(snapshot)
      snapshot.to_s.split(",").map do |pair|
        listing_id, quantity = pair.split(":", 2)
        { listing_id: listing_id, quantity: quantity }
      end
    end
end
