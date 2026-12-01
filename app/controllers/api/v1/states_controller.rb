module Api
  module V1
    # GET /api/v1/states: the 27 UFs accepted by the `states` filter, with links to their
    # open tenders and their landing page.
    class StatesController < BaseController
      def index
        render json: {
          data: BrazilianStates::ALL.map do |code, name|
            { code: code, name: name, links: { tenders: api_v1_tenders_url(states: code), page: state_url(code.downcase) } }
          end
        }
      end
    end
  end
end
