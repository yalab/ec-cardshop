class Order < ApplicationRecord
  STATUSES = {
    "awaiting_approval" => "承認待ち",
    "pending_payment" => "支払い待ち",
    "paid" => "支払い済み",
    "shipped" => "発送済み",
    "cancelled" => "キャンセル"
  }.freeze
  # Statuses in which the ordered quantity has been taken out of stock.
  STOCK_HELD = %w[pending_payment paid shipped].freeze
  OPEN = %w[awaiting_approval pending_payment].freeze
  PAYMENT_PERIOD = 7.days
  APPROVAL_PERIOD = 24.hours
  TAX_RATE = 10

  belongs_to :user
  belongs_to :api_token, optional: true
  has_many :items, -> { order(:listing_id) }, class_name: "OrderItem", dependent: :destroy

  validates :status, inclusion: { in: STATUSES.keys }
  validates :source, inclusion: { in: %w[web api mcp] }
  validates :shipping_name, presence: true, length: { maximum: 100 }
  validates :shipping_postal_code, format: { with: /\A\d{3}-?\d{4}\z/, message: "は 123-4567 の形式で入力してください" }
  validates :shipping_address, presence: true, length: { maximum: 300 }
  validates :shipping_phone, format: { with: /\A[0-9\-+]{10,15}\z/, message: "は数字とハイフンで入力してください" }

  # Prices are tax-inclusive, so the tax is the portion contained in the total, floored once per order.
  def self.included_tax(total_yen, rate = TAX_RATE)
    total_yen * rate / (100 + rate)
  end

  def to_param = number

  def status_label = STATUSES.fetch(status)

  def awaiting_approval? = status == "awaiting_approval"

  def cancellable_by_customer? = status.in?(OPEN)

  # A human confirming an order an agent prepared. Stock is only taken now.
  def approve!
    with_lock do
      raise Checkout::Error.new(:invalid_state, "この注文は承認できません。") unless awaiting_approval? && expires_at.future?

      items.includes(:listing).each do |item|
        unless item.listing.price_yen == item.unit_price_yen
          raise Checkout::Error.new(:price_changed, "#{item.card_name} の価格が変わったため承認できません。注文し直してください。")
        end
        Checkout::Stock.take!(item.listing_id, item.quantity, item.card_name)
      end
      update!(status: "pending_payment", expires_at: PAYMENT_PERIOD.from_now)
    end
  end

  # from: limits which statuses may be cancelled; it is re-checked under the row lock.
  def cancel!(from: OPEN + %w[paid])
    with_lock do
      raise Checkout::Error.new(:invalid_state, "この注文はキャンセルできません。") unless status.in?(from)

      items.each { |item| Checkout::Stock.put_back!(item.listing_id, item.quantity) } if status.in?(STOCK_HELD)
      update!(status: "cancelled", expires_at: nil)
    end
  end

  def mark_paid! = transition!("pending_payment", "paid")

  def mark_shipped! = transition!("paid", "shipped")

  private
    def transition!(from, to)
      with_lock do
        raise Checkout::Error.new(:invalid_state, "この操作は現在の状態ではできません。") unless status == from
        update!(status: to, expires_at: nil)
      end
    end
end
