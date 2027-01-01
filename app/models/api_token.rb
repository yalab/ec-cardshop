# A token a user hands to an AI agent or script. Only the digest is stored.
class ApiToken < ApplicationRecord
  PREFIX = "ecs_"

  belongs_to :user
  has_many :orders, dependent: :restrict_with_error

  attr_reader :plaintext

  validates :name, presence: true, length: { maximum: 50 }
  validates :order_limit_yen, :daily_limit_yen,
            numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 10_000_000 }

  before_validation :generate, on: :create

  scope :active, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }

  def self.digest(plaintext)
    OpenSSL::Digest::SHA256.hexdigest(plaintext)
  end

  def self.authenticate(plaintext)
    return unless plaintext.to_s.start_with?(PREFIX)

    active.find_by(token_digest: digest(plaintext))&.tap do |token|
      token.touch(:last_used_at) if token.last_used_at.nil? || token.last_used_at < 1.minute.ago
    end
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def active?
    revoked_at.nil? && expires_at.future?
  end

  # Whether an order of this size may be placed without a human confirming it.
  def auto_approves?(total_yen)
    return false if total_yen > order_limit_yen

    spent = orders.where(auto_approved: true, created_at: 24.hours.ago..).where.not(status: "cancelled").sum(:total_yen)
    spent + total_yen <= daily_limit_yen
  end

  private
    def generate
      @plaintext = PREFIX + SecureRandom.base58(40)
      self.token_digest = self.class.digest(@plaintext)
      self.expires_at ||= 90.days.from_now
    end
end
