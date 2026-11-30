# Public landing pages (one per state, one per niche): the open tenders of a fixed search,
# closest deadline first, with totals and links to the other landing pages.
module LandingPage
  extend ActiveSupport::Concern

  included do
    allow_unauthenticated_access
  end

  private
    # Loads the search, its totals and the watched tenders of the page for the view.
    def load_landing_page(search_params)
      @search = Tenders::Search.new(search_params.merge(sort: "closing", page: params[:page]))
      @totals = Tenders::Totals.of(@search.scope)
      @watched_tender_ids = watched_tender_ids(@search.results)
    end
end
