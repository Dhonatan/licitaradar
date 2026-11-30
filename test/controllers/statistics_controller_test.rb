require "test_helper"

class StatisticsControllerTest < ActionDispatch::IntegrationTest
  test "the statistics page shows totals and tables with bars by day, state, modality and niche" do
    travel_to Time.zone.parse("2026-11-28 10:00") do
      create_open_tender(state: "PE", estimated_value: 1_000, object_description: "Organização de eventos",
                         proposals_close_at: Time.zone.parse("2026-11-30 10:00"))
      create_open_tender(state: "SP", estimated_value: 2_000, proposals_close_at: Time.zone.parse("2026-12-20 10:00"))

      get statistics_path

      assert_response :success
      assert_select "h1", "Licitações abertas no Brasil em números"
      assert_select "#statistics-open .stat__value", "2"
      assert_select "#statistics-value .stat__value", "R$ 3.000,00"
      assert_select "#statistics-closing .stat__value", "1"
      assert_select "#statistics-generated-at time[datetime=?]", Time.zone.parse("2026-11-28 10:00").iso8601

      assert_select "#statistics-closing-days tbody tr", 7
      assert_select "#statistics-closing-days tbody tr:nth-child(1) th", "hoje (sáb, 28/11)"
      assert_select "#statistics-closing-days tbody tr:nth-child(3) td.numeric", text: "1"

      assert_select "#statistics-states tbody tr", 27
      assert_select "#statistics-states tbody tr:nth-child(1) th a[href=?]", state_path("pe"), text: "Pernambuco"
      assert_select "#statistics-states tbody tr:nth-child(1) rect[width='100.0']"
      assert_select "#statistics-states tbody tr:nth-child(2) rect[width='100.0']"
      assert_select "#statistics-states tbody tr:nth-child(3) rect[width='0.0']"

      assert_select "#statistics-modalities th a[href=?]", tenders_path(modality_ids: [ 6 ]), text: "Pregão - Eletrônico"
      assert_select "#statistics-niches th a[href=?]", niche_path("eventos")
      assert_select "svg.stat-bar[aria-hidden=true]"
    end
  end

  test "the statistics page works without open tenders" do
    get statistics_path

    assert_response :success
    assert_select "#statistics-open .stat__value", "0"
    assert_select "#statistics-modalities", /Nenhuma licitação aberta no momento/
  end

  test "the statistics are cached for the day" do
    travel_to Time.zone.parse("2026-11-28 10:00") do
      create_open_tender
      get statistics_path
      assert_select "#statistics-open .stat__value", "1"

      create_open_tender
      get statistics_path
      assert_select "#statistics-open .stat__value", "1"
    end
  end

  test "the footer links to the statistics" do
    get root_path

    assert_select ".site-footer a[href=?]", statistics_path
  end
end
