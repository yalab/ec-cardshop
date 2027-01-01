class CartItemsController < ApplicationController
  allow_unauthenticated_access

  def create
    listing = Listing.published.find(params[:listing_id])
    if listing.stock.zero?
      redirect_to card_path(listing.card_id), alert: "在庫がありません。"
    else
      persisted_cart.add(listing, params[:quantity])
      redirect_to cart_path, notice: "#{listing.card.name} をカートに入れました。"
    end
  end

  def update
    item = current_cart.items.find(params[:id])
    wanted = params[:quantity].to_i
    applied = current_cart.set_quantity(item.listing, wanted)
    redirect_to cart_path, (applied < wanted ? { alert: "在庫の都合で数量を #{applied} にしました。" } : {})
  end

  def destroy
    current_cart.items.find(params[:id]).destroy
    redirect_to cart_path, status: :see_other
  end
end
