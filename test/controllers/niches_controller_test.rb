require "test_helper"

class NichesControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier

  test "the niche page lists the niche's open tenders by deadline with totals" do
    later = create_open_tender(object_description: "Organização de eventos culturais", estimated_value: 5_000, proposals_close_at: 12.days.from_now)
    sooner = create_open_tender(object_description: "Serviço de cerimonial para formatura", state: "PB", estimated_value: 1_500,
                                proposals_close_at: 3.days.from_now)
    closed = create_open_tender(object_description: "Organização de eventos esportivos", proposals_close_at: 1.day.ago)
    unrelated = create_open_tender(object_description: "Aquisição de pneus")

    get niche_path("eventos")

    assert_response :success
    assert_select "h1", "Licitações de Eventos"
    assert_select "title", /Licitações de Eventos abertas/
    assert_select ".lead", /“eventos”/
    assert_select "#landing-open .stat__value", "2"
    assert_select "#landing-value .stat__value", "R$ 6.500,00"
    assert_select "#landing-closing .stat__value", "1"
    assert_select ".tender-card", 2
    assert_select ".tender-card:nth-child(1)##{dom_id(sooner)}"
    assert_select ".tender-card:nth-child(2)##{dom_id(later)}"
    assert_select "##{dom_id(closed)}", 0
    assert_select "##{dom_id(unrelated)}", 0
  end

  test "the niche page links to the filtered search, alerts and the other landing pages" do
    get niche_path("eventos")

    assert_select ".actions a[href=?]", tenders_path(niche: "eventos")
    assert_select ".actions a[href=?]", new_saved_search_path(niche: "eventos")
    assert_select ".landing-directory strong[aria-current=page]", "Eventos"
    assert_select ".landing-directory a[href=?]", niche_path("tecnologia-informacao")
    assert_select ".landing-directory a[href=?]", state_path("sp"), text: "São Paulo"
  end

  test "a niche without open tenders says so" do
    get niche_path("eventos")

    assert_select ".empty-state", /Nenhuma licitação de Eventos está aberta/
  end

  test "unknown niches are not found" do
    get niche_path("nao-existe")

    assert_response :not_found
  end
end
