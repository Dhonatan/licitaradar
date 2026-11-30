require "test_helper"

module Tenders
  class StatisticsTest < ActiveSupport::TestCase
    setup { Rails.cache.clear }

    test "totals by state, modality and niche count only tenders open for proposals" do
      travel_to Time.zone.parse("2026-11-28 10:00") do
        create_open_tender(state: "PE", modality_id: 6, estimated_value: 1_000, object_description: "Organização de eventos")
        create_open_tender(state: "PE", modality_id: 8, estimated_value: 0, object_description: "Aquisição de pneus")
        create_open_tender(state: "SP", modality_id: 6, estimated_value: 2_500, object_description: "Serviço de buffet")
        create_open_tender(state: "SP", proposals_close_at: 1.hour.ago)
        create_open_tender(state: "BA", status_id: 2)

        stats = Statistics.new.to_h

        assert_equal 3, stats[:open_count]
        assert_equal 3_500, stats[:open_value]
        assert_equal Time.zone.parse("2026-11-28 10:00"), stats[:generated_at]

        assert_equal 27, stats[:states].size
        assert_equal [ "PE", "SP" ], stats[:states].first(2).map { |row| row[:code] }
        assert_equal({ code: "PE", name: "Pernambuco", count: 2, value: 1_000 }, stats[:states].first)
        assert_equal({ code: "BA", name: "Bahia", count: 0, value: 0 }, stats[:states].find { |row| row[:code] == "BA" })

        assert_equal [ [ 6, 2, 3_500 ], [ 8, 1, 0 ] ], stats[:modalities].map { |row| row.values_at(:id, :count, :value) }
        assert_equal "Pregão - Eletrônico", stats[:modalities].first[:name]

        events = stats[:niches].find { |row| row[:slug] == "eventos" }
        assert_equal [ "Eventos", 2, 3_500 ], events.values_at(:name, :count, :value)
        assert_equal Niche.all.size, stats[:niches].size
      end
    end

    test "closing days are the next 7 calendar days in Brasília time" do
      travel_to Time.zone.parse("2026-11-28 10:00") do
        create_open_tender(proposals_close_at: Time.zone.parse("2026-11-28 23:30"), estimated_value: 100)
        create_open_tender(proposals_close_at: Time.zone.parse("2026-11-28 08:00"))
        create_open_tender(proposals_close_at: Time.zone.parse("2026-11-30 09:00"), estimated_value: 200)
        create_open_tender(proposals_close_at: Time.zone.parse("2026-11-30 21:00"), estimated_value: 300)
        create_open_tender(proposals_close_at: Time.zone.parse("2026-12-04 23:59"))
        create_open_tender(proposals_close_at: Time.zone.parse("2026-12-05 00:01"))

        days = Statistics.new.to_h[:closing_days]

        assert_equal (Date.new(2026, 11, 28)..Date.new(2026, 12, 4)).to_a, days.map { |day| day[:date] }
        assert_equal [ 1, 0, 2, 0, 0, 0, 1 ], days.map { |day| day[:count] }
        assert_equal 500, days[2][:value]
      end
    end

    test "cached statistics are computed once per day" do
      travel_to Time.zone.parse("2026-11-28 10:00") do
        create_open_tender
        assert_equal 1, Statistics.cached[:open_count]

        create_open_tender
        assert_equal 1, Statistics.cached[:open_count]
      end

      travel_to Time.zone.parse("2026-11-29 00:05") do
        assert_equal 2, Statistics.cached[:open_count]
      end
    end
  end
end
