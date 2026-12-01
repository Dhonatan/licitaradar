# Makes one attempt of a WebhookDelivery; the delivery schedules the next attempt itself
# (WebhookDelivery::RETRY_DELAYS) when this one fails. Deliveries deleted meanwhile (their
# endpoint was removed) are dropped.
class DeliverWebhookJob < ApplicationJob
  queue_as :default

  discard_on ActiveJob::DeserializationError

  def perform(delivery)
    delivery.attempt!
  end
end
