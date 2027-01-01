class Card < ApplicationRecord
  IMAGE_TYPES = %w[image/png image/jpeg image/webp].freeze
  MAX_IMAGE_SIZE = 5.megabytes

  has_many :listings, dependent: :restrict_with_error
  has_one_attached :image do |attachable|
    attachable.variant :thumb, resize_to_limit: [ 400, 560 ]
    attachable.variant :large, resize_to_limit: [ 800, 1120 ]
  end

  validates :game, :name, :set_name, :card_number, presence: true
  validates :card_number, uniqueness: { scope: %i[game set_name rarity] }
  validate :acceptable_image

  # Public catalog search shared by the web UI, the JSON API and MCP.
  # Listing filters must all match the same published listing.
  def self.search(params)
    cards = all
    if (q = params[:q].to_s.strip).present?
      like = "%#{sanitize_sql_like(q.first(100))}%"
      cards = cards.where("cards.name ILIKE :q OR cards.set_name ILIKE :q OR cards.card_number ILIKE :q", q: like)
    end
    cards = cards.where(game: params[:game].to_s) if params[:game].present?
    cards = cards.where(rarity: params[:rarity].to_s) if params[:rarity].present?

    listings = Listing.published
    %i[condition language finish].each do |key|
      listings = listings.where(key => params[key].to_s) if params[key].present?
    end
    listings = listings.where(price_yen: ..params[:max_price].to_s.to_i) if params[:max_price].present?
    listings = listings.in_stock if ActiveModel::Type::Boolean.new.cast(params[:in_stock])

    cards.where(id: listings.select(:card_id)).order(:name, :id)
  end

  def published_listings
    listings.select(&:published?).sort_by { |l| [ Listing::CONDITIONS.keys.index(l.condition), l.price_yen ] }
  end

  private
    def acceptable_image
      return unless (change = attachment_changes["image"])

      upload = change.attachable
      io = upload.is_a?(Hash) ? upload[:io] : upload
      # Sniff the bytes: the declared content type is whatever the client says it is.
      unless io.respond_to?(:read) && sniff(io).in?(IMAGE_TYPES)
        return errors.add(:image, "は PNG / JPEG / WebP にしてください")
      end
      errors.add(:image, "は 5MB 以下にしてください") if image.byte_size > MAX_IMAGE_SIZE
    end

    def sniff(io)
      Marcel::MimeType.for(io).tap { io.rewind }
    end
end
