require "test_helper"

class TenderUrlsTest < ActionDispatch::IntegrationTest
  setup do
    @tender = create_open_tender(object_description: "Serviço de buffet para formatura")
  end

  test "tender pages live at /licitacoes/:id-slug" do
    assert_equal "/licitacoes/#{@tender.id}-servico-de-buffet-para-formatura", tender_path(@tender)

    get tender_path(@tender)

    assert_response :success
    assert_select "h1", "Serviço de buffet para formatura"
    assert_select "link[rel=canonical][href=?]", "http://www.example.com#{tender_path(@tender)}"
  end

  test "the bare id and outdated slugs redirect permanently to the current URL" do
    get "/licitacoes/#{@tender.id}"
    assert_redirected_to tender_path(@tender)
    assert_response :moved_permanently

    get "/licitacoes/#{@tender.id}-objeto-antigo"
    assert_redirected_to tender_path(@tender)
    assert_response :moved_permanently
  end

  test "old /tenders URLs redirect permanently to /licitacoes" do
    get "/tenders/#{@tender.id}"
    assert_redirected_to "/licitacoes/#{@tender.id}"
    assert_response :moved_permanently
    follow_redirect!
    assert_redirected_to tender_path(@tender)

    get "/tenders?q=buffet&states%5B%5D=PE"
    assert_redirected_to "/licitacoes?q=buffet&states%5B%5D=PE"

    get "/tenders"
    assert_redirected_to "/licitacoes"

    get "/tenders.csv?q=buffet"
    assert_redirected_to "/licitacoes.csv?q=buffet"
  end

  test "the search, the details frame and the watch button use the new paths" do
    assert_equal "/licitacoes", tenders_path
    assert_equal "/licitacoes/#{@tender.to_param}/details", details_tender_path(@tender)
    assert_equal "/licitacoes/#{@tender.to_param}/watch", tender_watch_path(@tender)

    get tenders_path(q: "buffet")
    assert_select ".tender-card a[href=?]", tender_path(@tender)

    get details_tender_path(@tender)
    assert_response :success

    sign_in_as create_user
    post tender_watch_path(@tender)
    assert_redirected_to tender_path(@tender)
    assert Watch.exists?(tender: @tender)
  end

  test "two letters are a state page, digits a tender page" do
    get "/licitacoes/pe"
    assert_select "h1", "Licitações abertas em Pernambuco"

    get "/licitacoes/0"
    assert_response :not_found

    get "/licitacoes/abc"
    assert_response :not_found
  end

  test "the API keeps plain ids in its own links and accepts slugs" do
    headers = auth_headers(api_token_for(create_user))

    get api_v1_tender_path(@tender.to_param), headers: headers

    assert_response :success
    assert_equal "http://www.example.com/api/v1/tenders/#{@tender.id}", response.parsed_body.dig("data", "links", "self")
    assert_equal "http://www.example.com#{tender_path(@tender)}", response.parsed_body.dig("data", "links", "page")
  end
end
