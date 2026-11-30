require "test_helper"

# Titles, descriptions, canonical URLs and Open Graph tags of the public pages.
class SeoTest < ActionDispatch::IntegrationTest
  BASE_URL = "http://www.example.com".freeze

  def assert_seo_tags(title:, description:, canonical:)
    assert_select "title", title
    assert_select "meta[name=description][content=?]", description
    assert_select "link[rel=canonical][href=?]", canonical
    assert_select "meta[property='og:title'][content=?]", title
    assert_select "meta[property='og:description'][content=?]", description
    assert_select "meta[property='og:url'][content=?]", canonical
    assert_select "meta[property='og:site_name'][content=LicitaRadar]"
    assert_select "meta[property='og:locale'][content=pt_BR]"
    assert_select "meta[property='og:type'][content=website]"
  end

  test "home" do
    get root_path

    assert_seo_tags title: "LicitaRadar — licitações abertas para o seu nicho", description: ApplicationHelper::DEFAULT_DESCRIPTION,
                    canonical: "#{BASE_URL}/"
    assert_select "meta[name=robots]", 0
  end

  test "tender page" do
    tender = create_open_tender(object_description: "Serviço de buffet para formatura", estimated_value: 1_500,
                                proposals_close_at: Time.zone.parse("2030-03-10 14:00"))

    get tender_path(tender)

    assert_seo_tags title: "Serviço de buffet para formatura — LicitaRadar",
                    description: "Pregão - Eletrônico de Prefeitura Municipal de Exemplópolis (Exemplópolis/PE): " \
                                 "Serviço de buffet para formatura. Propostas até 10/03/2030 às 14:00. Valor estimado: R$ 1.500,00.",
                    canonical: "#{BASE_URL}#{tender_path(tender)}"
  end

  test "tender page description of a confidential estimate without deadline" do
    tender = create_open_tender(estimated_value: 0, proposals_close_at: nil, modality_name: nil, modality_id: nil,
                                agency_name: nil, city: nil, state: nil, object_description: nil)

    get tender_path(tender)

    assert_select "meta[name=description][content=?]", "Licitação: objeto não informado."
  end

  test "agency, state, niche and statistics pages have their own title, description and canonical URL" do
    create_open_tender(object_description: "Organização de eventos")

    {
      agency_path("00000000000191") => [ /Prefeitura Municipal de Exemplópolis/, /1 licitação aberta/ ],
      state_path("pe") => [ /Licitações abertas em Pernambuco/, /1 licitação aberta para propostas em Pernambuco/ ],
      niche_path("eventos") => [ /Licitações de Eventos/, /1 licitação aberta de Eventos/ ],
      statistics_path => [ /Estatísticas/, /licitações abertas para propostas no PNCP/ ]
    }.each do |path, (title, description)|
      get path

      assert_response :success
      assert_select "title", title
      assert_select "meta[name=description]" do |meta|
        assert_match description, meta.first["content"]
      end
      assert_select "link[rel=canonical][href=?]", "#{BASE_URL}#{path}"
      assert_select "meta[property='og:url'][content=?]", "#{BASE_URL}#{path}"
    end
  end

  test "the canonical URL drops query parameters but keeps the page number" do
    get state_path("pe", page: 2, utm_source: "newsletter")
    assert_select "link[rel=canonical][href=?]", "#{BASE_URL}#{state_path("pe", page: 2)}"

    get state_path("pe", page: 1)
    assert_select "link[rel=canonical][href=?]", "#{BASE_URL}#{state_path("pe")}"
  end

  test "filtered or paginated search results are not indexed" do
    get tenders_path
    assert_select "meta[name=robots]", 0

    get tenders_path(q: "buffet")
    assert_select "meta[name=robots][content=?]", "noindex, follow"

    get tenders_path(page: 2)
    assert_select "meta[name=robots][content=?]", "noindex, follow"
  end

  test "canonical URLs use the configured public host" do
    previous = Rails.configuration.x.public_base_url
    Rails.configuration.x.public_base_url = "https://licitaradar.example.com"

    get statistics_path

    assert_select "link[rel=canonical][href=?]", "https://licitaradar.example.com#{statistics_path}"
  ensure
    Rails.configuration.x.public_base_url = previous
  end

  test "descriptions are escaped once" do
    get niche_path("marketing-comunicacao")

    assert_select "meta[name=description]" do |meta|
      assert_match "de Marketing & comunicação no PNCP", meta.first["content"]
    end
    assert_includes response.body, "Marketing &amp; comunicação no PNCP"
    assert_not_includes response.body, "&amp;amp;"
  end

  test "long descriptions are cut at a word boundary" do
    tender = create_open_tender(object_description: "palavra " * 100)

    get tender_path(tender)

    assert_select "meta[name=description]" do |meta|
      assert_operator meta.first["content"].length, :<=, ApplicationHelper::MAX_DESCRIPTION_LENGTH
    end
  end
end
