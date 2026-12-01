module Webhooks
  # Turns an event into one WebhookDelivery per endpoint (same event id and body for all)
  # and enqueues them (DeliverWebhookJob). Every event has the same envelope:
  #
  #   { "id": "<uuid>", "type": "saved_search.matches", "created_at": "<ISO 8601>", "data": { ... } }
  #
  #   Webhooks::Dispatcher.saved_search_matches(user, digest.sections)
  #   Webhooks::Dispatcher.ping(endpoint)
  class Dispatcher
    class << self
      # One event per saved search with news, to every active endpoint of the user.
      def saved_search_matches(user, sections, now: Time.current)
        endpoints = user.webhook_endpoints.active.to_a
        return [] if endpoints.empty?

        events = Events.new
        sections.flat_map do |section|
          dispatch(endpoints, WebhookDelivery::MATCHES_EVENT, events.saved_search_matches(section), now: now)
        end
      end

      # The test event, also to an endpoint that is turned off (to check it before turning it on).
      def ping(endpoint, now: Time.current)
        dispatch([ endpoint ], WebhookDelivery::TEST_EVENT, Events.new.ping(endpoint), now: now).first
      end

      private
        def dispatch(endpoints, type, data, now:)
          event_id = SecureRandom.uuid
          payload = { id: event_id, type: type, created_at: now.iso8601, data: data }.to_json

          deliveries = endpoints.map do |endpoint|
            endpoint.prune_deliveries(now)
            endpoint.deliveries.create!(event: type, event_id: event_id, payload: payload)
          end
          deliveries.each(&:deliver_later)
        end
    end
  end
end
