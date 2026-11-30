require "test_helper"

class StatesControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier

  test "the state page lists the state's open tenders by deadline with totals" do
    later = create_open_tender(state: "PE", estimated_value: 3_000, proposals_close_at: 9.days.from_now)
    sooner = create_open_tender(state: "PE", estimated_value: 0, proposals_close_at: 2.days.from_now)
    closed = create_open_tender(state: "PE", proposals_close_at: 1.day.ago)
    elsewhere = create_open_tender(state: "PB")

    get state_path("pe")

    assert_response :success
    assert_select "h1", "Licitações abertas em Pernambuco"
    assert_select "title", /Licitações abertas em Pernambuco \(PE\)/
    assert_select ".lead", /Pernambuco \(PE\)/
    assert_select "#landing-open .stat__value", "2"
    assert_select "#landing-value .stat__value", "R$ 3.000,00"
    assert_select "#landing-closing .stat__value", "1"
    assert_select ".tender-card", 2
    assert_select ".tender-card:nth-child(1)##{dom_id(sooner)}"
    assert_select ".tender-card:nth-child(2)##{dom_id(later)}"
    assert_select "##{dom_id(closed)}", 0
    assert_select "##{dom_id(elsewhere)}", 0
  end

  test "the state page links to the filtered search, alerts, niches in the state and the other landing pages" do
    get state_path("pe")

    assert_select ".actions a[href=?]", tenders_path(states: [ "PE" ])
    assert_select ".actions a[href=?]", new_saved_search_path(states: [ "PE" ])
    assert_select "a[href=?]", tenders_path(niche: "eventos", states: [ "PE" ])
    assert_select ".landing-directory strong[aria-current=page]", "Pernambuco"
    assert_select ".landing-directory a[href=?]", state_path("pb"), text: "Paraíba"
    assert_select ".landing-directory a[href=?]", state_path("pe"), 0
    assert_select ".landing-directory a[href=?]", niche_path("eventos")
  end

  test "a state without open tenders says so" do
    get state_path("ac")

    assert_response :success
    assert_select ".empty-state", /Nenhuma licitação de Acre está aberta/
  end

  test "the state page is paginated" do
    (Tenders::Search::PER_PAGE + 1).times { |i| create_open_tender(state: "PE", proposals_close_at: (i + 1).days.from_now) }

    get state_path("pe")
    assert_select ".tender-card", Tenders::Search::PER_PAGE
    assert_select ".pagination a[rel=next][href=?]", state_path("pe", page: 2)

    get state_path("pe", page: 2)
    assert_select ".tender-card", 1
    assert_select ".pagination a[rel=prev][href=?]", state_path("pe")
  end

  test "upper case UFs redirect permanently to the lower case URL" do
    get "/licitacoes/PE?page=2"

    assert_redirected_to state_path("pe", page: 2)
    assert_response :moved_permanently
  end

  test "unknown states are not found" do
    get "/licitacoes/xx"

    assert_response :not_found
  end
end
