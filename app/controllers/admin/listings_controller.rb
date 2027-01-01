class Admin::ListingsController < Admin::BaseController
  def create
    card = Card.find(params[:card_id])
    respond(card.listings.new(listing_params), "出品を追加しました。")
  end

  def update
    listing = Listing.find(params[:id])
    # Stock is changed by a delta so that sales made while the form was open are not undone.
    delta = params[:stock_delta].to_i
    listing.with_lock do
      listing.assign_attributes(params.expect(listing: %i[price_yen published]))
      listing.stock += delta
      respond(listing, "出品を更新しました。")
    end
  end

  def destroy
    listing = Listing.find(params[:id])
    options = listing.destroy ? { notice: "出品を削除しました。" } : { alert: "注文のある出品は削除できません。非公開にしてください。" }
    redirect_to edit_admin_card_path(listing.card_id), status: :see_other, **options
  end

  private
    def respond(listing, message)
      options = listing.save ? { notice: message } : { alert: listing.errors.full_messages.to_sentence }
      redirect_to edit_admin_card_path(listing.card_id), status: :see_other, **options
    end

    def listing_params
      params.expect(listing: %i[condition language finish price_yen stock published])
    end
end
