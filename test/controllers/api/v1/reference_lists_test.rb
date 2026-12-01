require "test_helper"

module Api
  module V1
    # GET /api/v1/niches, /api/v1/modalities and /api/v1/states.
    class ReferenceListsTest < ActionDispatch::IntegrationTest
      setup do
        @headers = auth_headers(api_token_for(create_user))
      end

      test "require a valid bearer token" do
        [ api_v1_niches_path, api_v1_modalities_path, api_v1_states_path ].each do |path|
          get path
          assert_response :unauthorized, path
        end
      end

      test "niches lists the presets with links to their tenders" do
        get api_v1_niches_path, headers: @headers

        assert_response :success
        data = response.parsed_body["data"]
        assert_equal Niche.all.map(&:slug), data.pluck("slug")
        eventos = data.find { |niche| niche["slug"] == "eventos" }
        assert_equal Niche.find("eventos").name, eventos["name"]
        assert eventos["description"].present?
        assert_equal api_v1_tenders_url(niche: "eventos"), eventos.dig("links", "tenders")
        assert_equal "http://www.example.com/nichos/eventos", eventos.dig("links", "page")
      end

      test "the niche link lists the niche's open tenders" do
        match = create_open_tender(object_description: "Organização de eventos e cerimonial")
        create_open_tender(object_description: "Aquisição de pneus")

        get api_v1_niches_path, headers: @headers
        get response.parsed_body["data"].find { |niche| niche["slug"] == "eventos" }.dig("links", "tenders"), headers: @headers

        assert_equal [ match.id ], response.parsed_body["data"].pluck("id")
      end

      test "modalities lists every PNCP modality and which ones are synced" do
        get api_v1_modalities_path, headers: @headers

        assert_response :success
        data = response.parsed_body["data"]
        assert_equal Array(1..13), data.pluck("id")
        pregao = data.find { |modality| modality["id"] == 6 }
        assert_equal({ "id" => 6, "name" => "Pregão - Eletrônico", "competitive" => true,
                       "links" => { "tenders" => api_v1_tenders_url(modality_ids: 6) } }, pregao)
        leilao = data.find { |modality| modality["id"] == 1 }
        assert_equal [ false, nil ], [ leilao["competitive"], leilao.dig("links", "tenders") ]
        assert_equal Pncp::Modalities::COMPETITIVE, data.select { |modality| modality["competitive"] }.pluck("id")
      end

      test "states lists the 27 UFs with links" do
        get api_v1_states_path, headers: @headers

        assert_response :success
        data = response.parsed_body["data"]
        assert_equal 27, data.size
        assert_equal({ "code" => "PE", "name" => "Pernambuco",
                       "links" => { "tenders" => api_v1_tenders_url(states: "PE"), "page" => "http://www.example.com/licitacoes/pe" } },
                     data.find { |state| state["code"] == "PE" })
      end
    end
  end
end
