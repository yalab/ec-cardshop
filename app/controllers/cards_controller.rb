class CardsController < ApplicationController
  allow_unauthenticated_access
  PER_PAGE = 24

  def index
    @page = params[:page].to_s.to_i.clamp(1, 10_000)
    cards = Card.search(params).includes(:listings).with_attached_image
      .offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @has_next = cards.size > PER_PAGE
    @cards = cards.first(PER_PAGE)
    @games = Card.distinct.order(:game).pluck(:game)
    @rarities = Card.distinct.where.not(rarity: "").order(:rarity).pluck(:rarity)
  end

  def show
    @card = Card.includes(:listings).find(params[:id])
    @listings = @card.published_listings
    raise ActiveRecord::RecordNotFound if @listings.empty?
  end
end
