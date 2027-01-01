class Admin::OrdersController < Admin::BaseController
  ACTIONS = { "paid" => :mark_paid!, "shipped" => :mark_shipped!, "cancelled" => :cancel! }.freeze
  PER_PAGE = 50

  def index
    @page = params[:page].to_i.clamp(1, 10_000)
    scope = params[:status].present? ? Order.where(status: params[:status]) : Order.all
    orders = scope.includes(:user).order(created_at: :desc, id: :desc).offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @has_next = orders.size > PER_PAGE
    @orders = orders.first(PER_PAGE)
  end

  def show
    @order = Order.find_by!(number: params[:id])
  end

  def update
    order = Order.find_by!(number: params[:id])
    action = ACTIONS[params[:status]]
    return head :bad_request unless action

    order.public_send(action)
    redirect_to admin_order_path(order), notice: "更新しました。", status: :see_other
  rescue Checkout::Error => e
    redirect_to admin_order_path(order), alert: e.message, status: :see_other
  end
end
