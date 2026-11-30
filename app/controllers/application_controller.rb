class ApplicationController < ActionController::Base
  include Authentication

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :public_base_url

  private
    # Base of the absolute URLs given to search engines (canonical links, sitemaps,
    # robots.txt): https://APP_HOST in production, so every host serving the app points to
    # the same URLs; the request's own base URL elsewhere.
    def public_base_url
      Rails.configuration.x.public_base_url.presence || request.base_url
    end

    # The tenders of a page the signed-in user watches (one query), for the "Acompanhar" buttons.
    def watched_tender_ids(tenders)
      return Set.new unless authenticated?

      Current.user.watches.where(tender_id: tenders.map(&:id)).pluck(:tender_id).to_set
    end
end
