class OrderItem < ApplicationRecord
  belongs_to :order
  belongs_to :listing

  def subtotal_yen = unit_price_yen * quantity
end
