# Machine-readable entry points for agents and crawlers.
class DiscoveryController < ActionController::Base
  def llms
    expires_in 5.minutes, public: true
    render "discovery/llms", formats: :text, layout: false, content_type: "text/plain"
  end

  def sitemap
    @cards = Card.where(id: Listing.published.select(:card_id)).order(:id).limit(50_000)
    render "discovery/sitemap", formats: :xml, layout: false
  end
end
