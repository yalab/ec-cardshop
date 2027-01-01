class CartItem < ApplicationRecord
  belongs_to :cart, touch: true
  belongs_to :listing

  validates :quantity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: Listing::MAX_PER_ORDER }
end
