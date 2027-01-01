class CartsController < ApplicationController
  allow_unauthenticated_access

  def show
    @items = current_cart.items.includes(listing: :card).to_a
  end
end
