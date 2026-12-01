module Api
  module V1
    # GET /api/v1/modalities: the PNCP procurement modalities (ids accepted by the
    # `modality_ids` filter). Only the competitive ones are synced, so only they have
    # tenders in the search.
    class ModalitiesController < BaseController
      def index
        render json: {
          data: Pncp::Modalities::ALL.map do |id, name|
            competitive = Pncp::Modalities::COMPETITIVE.include?(id)
            {
              id: id,
              name: name,
              competitive: competitive,
              links: { tenders: (api_v1_tenders_url(modality_ids: id) if competitive) }
            }
          end
        }
      end
    end
  end
end
