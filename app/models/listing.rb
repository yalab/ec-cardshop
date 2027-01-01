# A sellable SKU: one card in a particular condition, language and finish.
class Listing < ApplicationRecord
  CONDITIONS = { "S" => "S (美品)", "A" => "A (ほぼ美品)", "B" => "B (傷あり)", "C" => "C (傷多め)" }.freeze
  LANGUAGES = { "ja" => "日本語", "en" => "英語" }.freeze
  FINISHES = { "normal" => "通常", "foil" => "Foil" }.freeze
  MAX_PER_ORDER = 10

  belongs_to :card
  has_many :order_items, dependent: :restrict_with_error

  scope :published, -> { where(published: true) }
  scope :in_stock, -> { where(stock: 1..) }

  validates :condition, inclusion: { in: CONDITIONS.keys }
  validates :language, inclusion: { in: LANGUAGES.keys }
  validates :finish, inclusion: { in: FINISHES.keys }
  validates :condition, uniqueness: { scope: %i[card_id language finish], message: "・言語・加工が同じ出品が既にあります" }
  validates :price_yen, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 10_000_000 }
  validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 1_000_000 }

  def detail
    "#{card.set_name} #{card.card_number} #{card.rarity} / 状態#{condition} / #{LANGUAGES[language]} / #{FINISHES[finish]}".squish
  end

  def max_quantity
    [ stock, MAX_PER_ORDER ].min
  end
end
