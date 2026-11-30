class ApplicationController < ActionController::Base
  include Authentication

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  private
    # The tenders of a page the signed-in user watches (one query), for the "Acompanhar" buttons.
    def watched_tender_ids(tenders)
      return Set.new unless authenticated?

      Current.user.watches.where(tender_id: tenders.map(&:id)).pluck(:tender_id).to_set
    end
end
