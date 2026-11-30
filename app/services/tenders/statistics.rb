module Tenders
  # Public statistics of the tenders open for proposals (/estatisticas): totals by state,
  # modality and niche and the deadlines of the next 7 days. Computed once a day (Brasília
  # date) and cached as plain hashes, so the page costs a cache read.
  #
  #   stats = Tenders::Statistics.cached
  #   stats[:open_count]                 # => 1234
  #   stats[:states].first               # => { code: "SP", name: "São Paulo", count: 210, value: 0.5e8 }
  class Statistics
    CACHE_KEY = "tenders/statistics/v1"
    CLOSING_DAYS = 7
    COUNT_AND_VALUE = [ Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(tenders.estimated_value), 0)") ].freeze

    def self.cached(now: Time.current)
      Rails.cache.fetch([ CACHE_KEY, now.to_date.iso8601 ], expires_in: 1.day) { new(now: now).to_h }
    end

    def initialize(now: Time.current)
      @now = now
    end

    def to_h
      totals = Totals.of(open_tenders)
      {
        generated_at: @now,
        open_count: totals.open_count,
        open_value: totals.open_value,
        closing_this_week: totals.closing_this_week,
        states: by_state,
        modalities: by_modality,
        niches: by_niche,
        closing_days: closing_days
      }
    end

    private
      def open_tenders
        Tender.where(status_id: Tender::PUBLISHED_STATUS_ID).where(Tender.arel_table[:proposals_close_at].gt(@now))
      end

      # Every UF (zero when it has no open tender), most tenders first.
      def by_state
        counts = open_tenders.where.not(state: nil).group(:state).pluck(:state, *COUNT_AND_VALUE).to_h { |state, count, value| [ state, [ count, value ] ] }
        rows = BrazilianStates::ALL.map do |code, name|
          count, value = counts.fetch(code, [ 0, 0 ])
          { code: code, name: name, count: count, value: value }
        end
        rows.sort_by { |row| [ -row[:count], row[:name] ] }
      end

      def by_modality
        rows = open_tenders.where.not(modality_id: nil).group(:modality_id).pluck(:modality_id, *COUNT_AND_VALUE).map do |id, count, value|
          { id: id, name: Pncp::Modalities.name_for(id), count: count, value: value }
        end
        rows.sort_by { |row| [ -row[:count], row[:id] ] }
      end

      def by_niche
        rows = Niche.all.map do |niche|
          count, value = open_tenders.where("tenders.searchable @@ to_tsquery('portuguese', ?)", niche.tsquery).pick(*COUNT_AND_VALUE)
          { slug: niche.slug, name: niche.name, count: count, value: value }
        end
        rows.sort_by { |row| -row[:count] }
      end

      # One row per calendar day (Brasília) from today on, with the open tenders closing that day.
      def closing_days
        today = @now.to_date
        days = (today...(today + CLOSING_DAYS)).to_a
        local_date = Arel.sql(Tender.sanitize_sql_array([ "((tenders.proposals_close_at AT TIME ZONE 'UTC') AT TIME ZONE ?)::date", Time.zone.tzinfo.name ]))
        counts = open_tenders.where(proposals_close_at: ..days.last.end_of_day).group(local_date).pluck(local_date, *COUNT_AND_VALUE)
          .to_h { |date, count, value| [ date, [ count, value ] ] }

        days.map do |date|
          count, value = counts.fetch(date, [ 0, 0 ])
          { date: date, count: count, value: value }
        end
      end
  end
end
