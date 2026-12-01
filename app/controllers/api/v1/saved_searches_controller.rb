module Api
  module V1
    # The saved searches of the token's owner. Criteria use the same names as the
    # /api/v1/tenders filters (q, niche, states, ...). PATCH changes only the attributes it
    # gets; GET .../notifications lists the tenders already sent for a search.
    class SavedSearchesController < BaseController
      # API names => SavedSearch attributes.
      CRITERIA = { q: :query, niche: :niche_slug }.freeze
      NOTIFICATIONS_PER_PAGE = 25
      MAX_NOTIFICATIONS_PER_PAGE = 100

      def index
        saved_searches = current_user.saved_searches.by_name
        render json: { data: saved_searches.map { |saved_search| SavedSearchSerializer.new(saved_search, self).as_json } }
      end

      def show
        render json: { data: SavedSearchSerializer.new(find_saved_search, self).as_json }
      end

      def create
        saved_search = current_user.saved_searches.new(saved_search_attributes)

        if saved_search.save
          render json: { data: SavedSearchSerializer.new(saved_search, self).as_json }, status: :created,
                 location: api_v1_saved_search_url(saved_search)
        else
          render_invalid saved_search
        end
      end

      def update
        saved_search = find_saved_search

        if saved_search.update(saved_search_attributes)
          render json: { data: SavedSearchSerializer.new(saved_search, self).as_json }
        else
          render_invalid saved_search
        end
      end

      # The tenders already sent for the search (daily digest), most recently sent first.
      def notifications
        saved_search = find_saved_search
        page = page_param
        per_page = per_page_param(default: NOTIFICATIONS_PER_PAGE, max: MAX_NOTIFICATIONS_PER_PAGE)
        total_count = saved_search.notifications.count
        notifications = saved_search.notifications.preload(:tender).order(sent_at: :desc, id: :desc)
                                    .offset((page - 1) * per_page).limit(per_page)

        render json: {
          data: notifications.map do |notification|
            { sent_at: notification.sent_at.iso8601, tender: TenderSerializer.new(notification.tender, self).as_json }
          end,
          meta: pagination_meta(page, per_page, total_count)
        }
      end

      def destroy
        find_saved_search.destroy
        head :no_content
      end

      private
        def render_invalid(saved_search)
          render_error :unprocessable_content, "invalid", saved_search.errors.full_messages.to_sentence,
                       details: saved_search.errors.to_hash.transform_keys { |attribute| CRITERIA.key(attribute) || attribute }
        end

        def find_saved_search
          current_user.saved_searches.find(params[:id])
        end

        def saved_search_attributes
          params.expect(saved_search: [ :name, :q, :niche, :min_value, :max_value, :closing_within, :active, :notify_daily,
                                        states: [], modality_ids: [] ])
                .transform_keys { |key| CRITERIA.fetch(key.to_sym, key).to_s }
        end
    end
  end
end
