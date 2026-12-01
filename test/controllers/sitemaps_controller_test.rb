require "test_helper"

class SitemapsControllerTest < ActionDispatch::IntegrationTest
  BASE_URL = "http://www.example.com".freeze

  def locs
    Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
  end

  test "the sitemap index lists the pages, agencies and tenders sitemaps" do
    create_open_tender

    get "/sitemap.xml"

    assert_response :success
    assert_equal "application/xml", response.media_type
    assert_equal [ "#{BASE_URL}/sitemaps/paginas.xml", "#{BASE_URL}/sitemaps/orgaos-1.xml", "#{BASE_URL}/sitemaps/licitacoes-1.xml" ], locs
    assert_includes response.headers["Cache-Control"], "public"
  end

  test "the sitemap index splits tenders and agencies into files of URLS_PER_FILE" do
    stub_const(SitemapsController, :URLS_PER_FILE, 2) do
      3.times { create_open_tender }
      create_open_tender(agency_cnpj: "11111111000191")

      get "/sitemap.xml"

      assert_equal %w[ paginas orgaos-1 licitacoes-1 licitacoes-2 ].map { |name| "#{BASE_URL}/sitemaps/#{name}.xml" }, locs

      get "/sitemaps/licitacoes-2.xml"
      assert_equal 2, locs.size
      get "/sitemaps/licitacoes-3.xml"
      assert_response :not_found
    end
  end

  test "without open tenders the index only lists the pages sitemap" do
    create_open_tender(proposals_close_at: 1.day.ago)

    get "/sitemap.xml"

    assert_equal [ "#{BASE_URL}/sitemaps/paginas.xml" ], locs
  end

  test "the pages sitemap has the home, statistics and every state and niche landing page" do
    get "/sitemaps/paginas.xml"

    assert_response :success
    assert_includes locs, "#{BASE_URL}/"
    assert_includes locs, "#{BASE_URL}#{statistics_path}"
    assert_includes locs, "#{BASE_URL}#{state_path("pe")}"
    assert_includes locs, "#{BASE_URL}#{niche_path("eventos")}"
    assert_equal 2 + BrazilianStates::ALL.size + Niche.all.size, locs.size
  end

  test "the tenders sitemap lists open tenders with lastmod and leaves closed tenders out" do
    open = create_open_tender(source_updated_at: Time.zone.parse("2026-11-20 10:00"))
    closed = create_open_tender(proposals_close_at: 1.hour.ago)
    cancelled = create_open_tender(status_id: 3)

    get "/sitemaps/licitacoes-1.xml"

    assert_response :success
    assert_equal [ "#{BASE_URL}#{tender_path(open)}" ], locs
    assert_not_includes response.body, tender_path(closed)
    assert_not_includes response.body, tender_path(cancelled)
    assert_includes response.body, "<lastmod>2026-11-20T10:00:00-03:00</lastmod>"
  end

  test "the agencies sitemap lists agencies with open tenders only" do
    create_open_tender(agency_cnpj: "00000000000191")
    create_open_tender(agency_cnpj: "00000000000191")
    create_open_tender(agency_cnpj: "11111111000191", proposals_close_at: 1.day.ago)
    create_open_tender(agency_cnpj: "123")

    get "/sitemaps/orgaos-1.xml"

    assert_response :success
    assert_equal [ "#{BASE_URL}#{agency_path("00000000000191")}" ], locs
  end

  test "sitemaps use the configured public host" do
    create_open_tender

    with_public_base_url("https://licitaradar.example.com") do
      get "/sitemap.xml"
      assert locs.all? { |loc| loc.start_with?("https://licitaradar.example.com/sitemaps/") }

      get "/sitemaps/paginas.xml"
      assert_includes locs, "https://licitaradar.example.com/"
    end
  end

  test "robots.txt points to the sitemap and keeps private pages out" do
    get "/robots.txt"

    assert_response :success
    assert_equal "text/plain", response.media_type
    assert_includes response.body, "Sitemap: #{BASE_URL}/sitemap.xml"
    assert_includes response.body, "Disallow: /api/"
    assert_includes response.body, "Disallow: /minhas-licitacoes"
    assert_includes response.body, "Disallow: /webhooks"
    assert_includes response.body, "Disallow: #{tenders_path}?"
    assert_no_match(/^Disallow: \/$/, response.body)
  end

  private
    def stub_const(klass, name, value)
      previous = klass.send(:remove_const, name)
      klass.const_set(name, value)
      yield
    ensure
      klass.send(:remove_const, name)
      klass.const_set(name, previous)
    end

    def with_public_base_url(url)
      previous = Rails.configuration.x.public_base_url
      Rails.configuration.x.public_base_url = url
      yield
    ensure
      Rails.configuration.x.public_base_url = previous
    end
end
