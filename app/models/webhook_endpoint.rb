# A URL that receives a user's events as signed JSON POSTs (docs/WEBHOOKS.md). Today the
# only real event is `saved_search.matches`, sent by the daily digest; `ping` is the test
# event of the "Enviar evento de teste" button.
#
# The URL must be https and resolve to public addresses only (Webhooks::AddressGuard,
# checked again on every delivery). The secret signs every request
# (Webhooks::Signature); it is stored as is because it is needed to sign, and shown to
# its owner on the webhook's page.
#
# After MAX_CONSECUTIVE_FAILURES deliveries in a row failed (each after all its retries)
# the endpoint is turned off and its owner gets an e-mail; turning it on again resets the
# count.
class WebhookEndpoint < ApplicationRecord
  MAX_PER_USER = 5
  MAX_DESCRIPTION_LENGTH = 100
  SECRET_PREFIX = "whsec_".freeze
  MAX_CONSECUTIVE_FAILURES = 5
  # Finished deliveries older than this are deleted when new ones are created.
  DELIVERY_LOG_RETENTION = 30.days

  # Webhooks::AddressGuard reasons => error messages for the URL field.
  URL_ERRORS = {
    invalid_url: "não é uma URL válida",
    https_required: "precisa começar com https://",
    credentials: "não pode conter usuário e senha",
    unresolvable: "não foi encontrada: confira o domínio",
    private_address: "aponta para um endereço privado ou local, o que não é permitido"
  }.freeze

  belongs_to :user
  has_many :deliveries, class_name: "WebhookDelivery", dependent: :delete_all

  normalizes :url, with: ->(url) { url.strip }
  normalizes :description, with: ->(description) { description.squish.presence }

  before_validation :assign_secret, on: :create
  before_save :track_active_changes

  validates :url, presence: true, length: { maximum: Webhooks::AddressGuard::MAX_URL_LENGTH }
  validates :description, length: { maximum: MAX_DESCRIPTION_LENGTH }
  validates :secret, presence: true
  validate :url_must_be_allowed, if: :will_save_change_to_url?
  validate :endpoints_per_user_limit, on: :create

  scope :active, -> { where(active: true) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def self.generate_secret
    "#{SECRET_PREFIX}#{SecureRandom.base58(32)}"
  end

  def regenerate_secret!
    update!(secret: self.class.generate_secret)
  end

  # Which address to show: the description, or the URL's host.
  def display_name
    description.presence || URI.parse(url).host.presence || url
  rescue URI::InvalidURIError
    url
  end

  # A delivery arrived (2xx): the failure streak is over.
  def record_success!(at = Time.current)
    update_columns(consecutive_failures: 0, last_succeeded_at: at, updated_at: at)
  end

  # A delivery failed after all its retries. Turns the endpoint off (and tells its owner)
  # at the MAX_CONSECUTIVE_FAILURES-th failure in a row. Returns true when it did.
  def record_failure!(at = Time.current)
    self.class.where(id: id).update_all([ "consecutive_failures = consecutive_failures + 1, last_failed_at = ?, updated_at = ?", at, at ])
    reload
    return false if consecutive_failures < MAX_CONSECUTIVE_FAILURES

    reason = "Desativado automaticamente: #{consecutive_failures} entregas seguidas falharam."
    disabled = self.class.where(id: id, active: true)
                   .update_all(active: false, disabled_at: at, disabled_reason: reason, updated_at: at)
    reload
    return false if disabled.zero?

    WebhookMailer.disabled(self).deliver_later
    true
  end

  def prune_deliveries(now = Time.current)
    deliveries.where(created_at: ...(now - DELIVERY_LOG_RETENTION)).where.not(status: "pending").delete_all
  end

  private
    def assign_secret
      self.secret = self.class.generate_secret if secret.blank?
    end

    # Turning it on clears the failure streak; turning it off by hand records when.
    def track_active_changes
      return unless will_save_change_to_active? && persisted?

      if active?
        self.consecutive_failures = 0
        self.disabled_at = nil
        self.disabled_reason = nil
      else
        self.disabled_at ||= Time.current
        self.disabled_reason ||= "Desativado por você."
      end
    end

    def url_must_be_allowed
      return if url.blank?

      Webhooks::AddressGuard.new.check!(url)
    rescue Webhooks::AddressGuard::Blocked => error
      errors.add(:url, URL_ERRORS.fetch(error.reason, URL_ERRORS[:invalid_url]))
    end

    def endpoints_per_user_limit
      return unless user && user.webhook_endpoints.count >= MAX_PER_USER

      errors.add(:base, "Você já tem #{MAX_PER_USER} webhooks, o máximo por conta. Exclua um para criar outro.")
    end
end
