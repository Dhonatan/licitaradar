module Api
  module V1
    # GET /api/v1/niches: the niche presets (config/niches.yml) accepted by the `niche`
    # filter of /api/v1/tenders and of saved searches, in the website's order.
    class NichesController < BaseController
      def index
        render json: {
          data: Niche.all.map do |niche|
            {
              slug: niche.slug,
              name: niche.name,
              description: niche.description,
              links: { tenders: api_v1_tenders_url(niche: niche.slug), page: niche_url(niche) }
            }
          end
        }
      end
    end
  end
end
