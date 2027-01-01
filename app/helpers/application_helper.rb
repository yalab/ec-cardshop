module ApplicationHelper
  def mcp_endpoint
    "#{request.base_url}/mcp"
  end

  def yen(amount)
    "¥#{number_with_delimiter(amount)}"
  end

  def button_classes(kind = :primary)
    base = "inline-block cursor-pointer rounded-md px-4 py-2 text-sm font-semibold focus:outline-2 focus:outline-offset-2 "
    base + { primary: "bg-indigo-600 text-white hover:bg-indigo-500 focus:outline-indigo-600",
             secondary: "border border-gray-300 bg-white text-gray-800 hover:bg-gray-50",
             danger: "border border-red-300 bg-white text-red-700 hover:bg-red-50" }.fetch(kind)
  end

  def input_classes
    "rounded-md border border-gray-300 bg-white px-3 py-2 text-sm"
  end

  def card_image(card, variant, **options)
    if card.image.attached?
      image_tag card.image.variant(variant), alt: card.name, loading: "lazy", **options
    else
      tag.div("画像なし", class: "flex aspect-[5/7] w-full items-center justify-center rounded-md bg-gray-200 text-sm text-gray-500")
    end
  end

  # schema.org markup so that search engines and agents can read offers without scraping.
  def product_json_ld(card, listings)
    data = {
      "@context": "https://schema.org", "@type": "Product",
      name: card.name, sku: "card-#{card.id}", category: card.game,
      description: card.description.presence || "#{card.set_name} #{card.card_number} #{card.rarity}".squish,
      offers: listings.map do |l|
        { "@type": "Offer", sku: l.id.to_s, name: l.detail, price: l.price_yen, priceCurrency: "JPY",
          url: card_url(card),
          availability: "https://schema.org/#{l.stock.positive? ? 'InStock' : 'OutOfStock'}",
          itemCondition: "https://schema.org/#{l.condition == 'S' ? 'NewCondition' : 'UsedCondition'}" }
      end
    }
    data[:image] = url_for(card.image) if card.image.attached?
    # json_escape keeps card text from closing the script element.
    tag.script(json_escape(data.to_json).html_safe, type: "application/ld+json")
  end
end
