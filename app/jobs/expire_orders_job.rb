class ExpireOrdersJob < ApplicationJob
  def perform
    Order.where(status: Order::OPEN, expires_at: ..Time.current).find_each do |order|
      order.cancel!(from: Order::OPEN)
    rescue Checkout::Error
      # Paid or cancelled since it was selected.
    end
  end
end
