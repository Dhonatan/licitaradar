module Webhooks
  # The "data" of each webhook event (docs/WEBHOOKS.md). Tenders and saved searches use
  # the API v1 serializers, so an integration parses one format for both.
  class Events
    include Rails.application.routes.url_helpers

    # The new matches of one saved search, as in the daily e-mail: the most urgent
    # tenders (at most SavedSearches::Digest::TENDERS_PER_SEARCH) and how many there are.
    def saved_search_matches(section)
      {
        saved_search: Api::V1::SavedSearchSerializer.new(section.saved_search, self).as_json,
        total_count: section.total_count,
        remaining_count: section.remaining_count,
        tenders: section.tenders.map { |tender| Api::V1::TenderSerializer.new(tender, self).as_json }
      }
    end

    def ping(endpoint)
      {
        message: "Evento de teste do LicitaRadar: se você recebeu isto, o webhook está funcionando.",
        webhook: { id: endpoint.id, url: endpoint.url, description: endpoint.description }
      }
    end

    # Absolute links point to the public host, like the e-mails.
    def default_url_options
      ActionMailer::Base.default_url_options || {}
    end
  end
end
