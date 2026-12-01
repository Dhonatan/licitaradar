# One event sent (or being sent) to a WebhookEndpoint: the exact JSON body that is signed
# and POSTed, and the outcome of the attempts. DeliverWebhookJob makes each attempt;
# failures (non-2xx answers and network errors) are retried after RETRY_DELAYS, so a
# delivery is tried at most MAX_ATTEMPTS times over about 8.5 hours. The test event
# (`ping`) is tried once and its failure does not count against the endpoint.
#
# Receivers should use the X-LicitaRadar-Delivery header (the event id, the same on every
# retry) to ignore an event they already processed.
class WebhookDelivery < ApplicationRecord
  RETRY_DELAYS = [ 1.minute, 5.minutes, 30.minutes, 2.hours, 6.hours ].freeze
  MAX_ATTEMPTS = RETRY_DELAYS.size + 1
  MATCHES_EVENT = "saved_search.matches".freeze
  TEST_EVENT = "ping".freeze
  EVENTS = [ MATCHES_EVENT, TEST_EVENT ].freeze

  belongs_to :webhook_endpoint

  enum :status, { pending: "pending", succeeded: "succeeded", failed: "failed" }, validate: true

  validates :event, inclusion: { in: EVENTS }
  validates :event_id, :payload, presence: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def test_event?
    event == TEST_EVENT
  end

  def max_attempts
    test_event? ? 1 : MAX_ATTEMPTS
  end

  def deliver_later(wait: nil)
    DeliverWebhookJob.set(wait: wait).perform_later(self)
  end

  # The headers of an attempt made at `timestamp` (Unix seconds).
  def request_headers(timestamp)
    {
      "X-LicitaRadar-Event" => event,
      "X-LicitaRadar-Delivery" => event_id,
      "X-LicitaRadar-Timestamp" => timestamp.to_s,
      Webhooks::Signature::HEADER => Webhooks::Signature.header(webhook_endpoint.secret, timestamp, payload)
    }
  end

  # Makes one attempt and records it; schedules the next one with backoff while attempts
  # remain, otherwise closes the delivery as failed (and counts the failure against the
  # endpoint). Returns true when the endpoint answered 2xx.
  def attempt!(sender: Webhooks::HttpSender.new, now: Time.current)
    return false unless pending?

    endpoint = webhook_endpoint
    if !endpoint.active? && !test_event?
      update!(status: :failed, error_message: "Não enviado: o webhook está desativado.", completed_at: now, next_attempt_at: nil)
      return false
    end

    result = sender.post(endpoint.url, payload, request_headers(now.to_i))
    self.attempts += 1
    self.last_attempt_at = now
    self.response_code = result.status
    self.response_body = result.body.presence
    self.error_message = result.error || ("Resposta HTTP #{result.status}" unless result.success?)

    if result.success?
      update!(status: :succeeded, completed_at: now, next_attempt_at: nil)
      endpoint.record_success!(now)
    elsif result.retryable? && attempts < max_attempts
      delay = RETRY_DELAYS.fetch(attempts - 1)
      update!(next_attempt_at: now + delay)
      deliver_later(wait: delay)
    else
      update!(status: :failed, completed_at: now, next_attempt_at: nil)
      endpoint.record_failure!(now) unless test_event?
    end

    result.success?
  end
end
