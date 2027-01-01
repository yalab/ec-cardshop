class Cart < ApplicationRecord
  belongs_to :user, optional: true
  has_many :items, -> { order(:id) }, class_name: "CartItem", dependent: :destroy

  # Sets the quantity of a listing, clamped to what can actually be bought. Returns the applied quantity.
  def set_quantity(listing, quantity)
    quantity = quantity.to_i.clamp(0, listing.max_quantity)
    item = items.find_or_initialize_by(listing: listing)
    if quantity.zero?
      item.destroy if item.persisted?
    else
      item.update!(quantity: quantity)
    end
    items.reset
    quantity
  end

  def add(listing, quantity)
    current = items.find_by(listing: listing)&.quantity.to_i
    set_quantity(listing, current + quantity.to_i.clamp(1, Listing::MAX_PER_ORDER))
  end

  # Moves a guest cart into this one. Returns true when any quantity had to be reduced.
  def merge!(other)
    return false if other.nil? || other.id == id

    clamped = false
    transaction do
      other.items.includes(:listing).each do |item|
        wanted = items.find_by(listing_id: item.listing_id)&.quantity.to_i + item.quantity
        clamped = true if set_quantity(item.listing, wanted) < wanted
      end
      other.destroy!
    end
    clamped
  end

  def total_yen
    items.sum { |i| i.listing.price_yen * i.quantity }
  end
end
