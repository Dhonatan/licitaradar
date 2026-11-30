require "test_helper"

class AgenciesControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier

  CNPJ = "00000000000191".freeze

  test "the agency page shows the agency, its totals and its open tenders by deadline" do
    later = create_open_tender(object_description: "Serviço de buffet", estimated_value: 2_500, proposals_close_at: 20.days.from_now)
    sooner = create_open_tender(object_description: "Locação de palco", estimated_value: 1_000, proposals_close_at: 2.days.from_now)
    closed = create_open_tender(object_description: "Aquisição de pneus", proposals_close_at: 1.day.ago)
    other = create_open_tender(object_description: "Material de limpeza", agency_cnpj: "11111111000191", agency_name: "Outro Órgão")

    get agency_path(CNPJ)

    assert_response :success
    assert_select "h1", "Prefeitura Municipal de Exemplópolis"
    assert_select ".agency header", text: /CNPJ 00\.000\.000\/0001-91/
    assert_select ".agency header", text: /Exemplópolis\/PE/
    assert_select "#agency-open .stat__value", "2"
    assert_select "#agency-value .stat__value", "R$ 3.500,00"
    assert_select "#agency-closing .stat__value", "1"
    assert_select "#agency-known .stat__value", "3"
    assert_select ".tender-card", 2
    assert_select ".tender-card:nth-child(1)##{dom_id(sooner)}"
    assert_select ".tender-card:nth-child(2)##{dom_id(later)}"
    assert_select "##{dom_id(closed)}", 0
    assert_select "##{dom_id(other)}", 0
    assert_select "title", /Prefeitura Municipal de Exemplópolis/
  end

  test "the agency page is public and shows the watch buttons of a signed-in user" do
    tender = create_open_tender
    user = create_user
    Watch.watch!(user, tender)

    get agency_path(CNPJ)
    assert_response :success

    sign_in_as user
    get agency_path(CNPJ)
    assert_select "##{dom_id(tender, :watch)}"
  end

  test "an agency without open tenders says so" do
    create_open_tender(proposals_close_at: 1.day.ago)

    get agency_path(CNPJ)

    assert_response :success
    assert_select ".tender-card", 0
    assert_select ".empty-state", /Nenhuma licitação deste órgão está aberta/
  end

  test "the open tenders are paginated" do
    (AgenciesController::PER_PAGE + 1).times { |i| create_open_tender(proposals_close_at: (i + 1).days.from_now) }

    get agency_path(CNPJ)
    assert_select ".tender-card", AgenciesController::PER_PAGE
    assert_select ".pagination a[rel=next][href=?]", agency_path(CNPJ, page: 2)

    get agency_path(CNPJ, page: 2)
    assert_select ".tender-card", 1
    assert_select ".pagination a[rel=prev][href=?]", agency_path(CNPJ)

    get agency_path(CNPJ, page: 99)
    assert_response :success
    assert_select ".tender-card", 1
  end

  test "unknown agencies and malformed CNPJs are not found" do
    create_open_tender

    get agency_path("11111111000191")
    assert_response :not_found

    get "/orgaos/123"
    assert_response :not_found
  end

  test "agency names link to the agency page on results, tender pages and the watchlist" do
    tender = create_open_tender
    user = create_user
    Watch.watch!(user, tender)

    get tenders_path
    assert_select ".tender-card a[href=?][data-turbo-frame=_top]", agency_path(CNPJ), text: "Prefeitura Municipal de Exemplópolis"

    get tender_path(tender)
    assert_select ".tender-detail header a[href=?]", agency_path(CNPJ)
    assert_select ".details dd a[href=?]", agency_path(CNPJ)

    sign_in_as user
    get watches_path
    assert_select ".watch-list a[href=?]", agency_path(CNPJ)
  end

  test "tenders without a valid agency CNPJ show the name without a link" do
    tender = create_open_tender(agency_cnpj: "123", agency_name: "Órgão Sem CNPJ")

    get tender_path(tender)

    assert_select ".tender-detail header", text: /Órgão Sem CNPJ/
    assert_select ".tender-detail header a[href^='/orgaos']", 0
  end
end
