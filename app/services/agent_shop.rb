# What an AI agent or script can do. The JSON API and the MCP server are both thin
# layers over this, so they cannot drift apart.
class AgentShop
  PER_PAGE = 24
  SEARCH_KEYS = %i[q game rarity condition language finish max_price in_stock].freeze

  class Unauthorized < StandardError; end

  def initialize(url_helpers:, token: nil, source: "api")
    @urls = url_helpers
    @token = token
    @source = source
  end

  def search_cards(params)
    params = params.to_h.with_indifferent_access
    page = params[:page].to_s.to_i.clamp(1, 10_000)
    cards = Card.search(params.slice(*SEARCH_KEYS)).includes(:listings).offset((page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    { cards: cards.first(PER_PAGE).map { card_json(_1) }, page: page, has_next: cards.size > PER_PAGE }
  end

  def card(id)
    card = Card.includes(:listings).where(id: Listing.published.select(:card_id)).find(id)
    card_json(card)
  end

  def quote(items)
    quote = Checkout::Quote.new(items)
    {
      lines: quote.lines.map do |line|
        { listing_id: line.listing.id, name: line.listing.card.name, detail: line.listing.detail, quantity: line.quantity,
          unit_price_yen: line.listing.price_yen, subtotal_yen: line.subtotal_yen, available: line.available? }
      end,
      total_yen: quote.total_yen,
      tax_yen: quote.tax_yen
    }
  end

  def place_order(items:, shipping:, expected_total_yen:, idempotency_key:)
    result = Checkout::PlaceOrder.new(
      user: token.user, api_token: token, source: @source, items: items, shipping: shipping,
      expected_total_yen: expected_total_yen, idempotency_key: idempotency_key
    ).call
    [ order_json(result.order), result.replayed ]
  end

  # A token only ever sees the orders it created, and never shipping addresses.
  def orders
    { orders: token.orders.includes(:items).order(created_at: :desc, id: :desc).limit(50).map { order_json(_1) } }
  end

  def order(number)
    order_json(find_order(number))
  end

  def cancel_order(number)
    order = find_order(number)
    order.cancel!(from: Order::OPEN)
    order_json(order)
  end

  private
    def token
      @token or raise Unauthorized
    end

    def find_order(number)
      token.orders.find_by!(number: number.to_s)
    end

    def card_json(card)
      {
        id: card.id, game: card.game, name: card.name, set_name: card.set_name, card_number: card.card_number,
        rarity: card.rarity, description: card.description, url: @urls.card_url(card),
        listings: card.published_listings.map do |l|
          { listing_id: l.id, condition: l.condition, language: l.language, finish: l.finish, price_yen: l.price_yen, stock: l.stock }
        end
      }
    end

    def order_json(order)
      json = {
        number: order.number, status: order.status, total_yen: order.total_yen, tax_yen: order.tax_yen,
        created_at: order.created_at.iso8601, expires_at: order.expires_at&.iso8601, url: @urls.order_url(order),
        items: order.items.map { { listing_id: _1.listing_id, name: _1.card_name, detail: _1.detail, unit_price_yen: _1.unit_price_yen, quantity: _1.quantity } }
      }
      if order.awaiting_approval?
        json[:approval_url] = @urls.order_url(order)
        json[:next_step] = "Ask the user to open approval_url and confirm. Stock is not reserved until they do."
      end
      json
    end
end
