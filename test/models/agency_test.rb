require "test_helper"

class AgencyTest < ActiveSupport::TestCase
  CNPJ = "00000000000191".freeze

  test "find builds the agency from its most recently updated tender" do
    create_open_tender(agency_name: "Prefeitura Antiga", source_updated_at: 3.days.ago, agency_sphere: "E", agency_power: "L")
    create_open_tender(agency_name: "Prefeitura Municipal de Exemplópolis", source_updated_at: 1.day.ago, agency_sphere: "M", agency_power: "E")
    create_open_tender(agency_name: "Sem data", source_updated_at: nil)

    agency = Agency.find("00.000.000/0001-91")

    assert_equal CNPJ, agency.cnpj
    assert_equal "Prefeitura Municipal de Exemplópolis", agency.name
    assert_equal [ "M", "E" ], [ agency.sphere, agency.power ]
    assert_equal CNPJ, agency.to_param
  end

  test "the location is the city where most of the agency's tenders are" do
    create_open_tender(city: "Exemplópolis", state: "PE")
    2.times { create_open_tender(city: "Vila Fictícia", state: "PB") }
    create_open_tender(city: nil, state: nil)

    agency = Agency.find(CNPJ)

    assert_equal [ "Vila Fictícia", "PB" ], [ agency.city, agency.state ]
  end

  test "find raises RecordNotFound for unknown or invalid CNPJs" do
    create_open_tender

    assert_raises(ActiveRecord::RecordNotFound) { Agency.find("11111111000191") }
    assert_raises(ActiveRecord::RecordNotFound) { Agency.find("123") }
    assert_nil Agency.find_by_cnpj(nil)
  end

  test "an agency without a name gets a placeholder" do
    create_open_tender(agency_name: nil)

    assert_equal "Órgão sem nome informado", Agency.find(CNPJ).name
  end

  test "totals count open tenders, their estimated value, the ones closing this week and every known tender" do
    create_open_tender(estimated_value: 1_000, proposals_close_at: 2.days.from_now)
    create_open_tender(estimated_value: 0, proposals_close_at: 20.days.from_now)
    create_open_tender(estimated_value: 500, proposals_close_at: 1.day.ago)
    create_open_tender(estimated_value: 700, agency_cnpj: "11111111000191")

    totals = Agency.find(CNPJ).totals

    assert_equal 2, totals.open_count
    assert_equal 1_000, totals.open_value
    assert_equal 1, totals.closing_this_week
    assert_equal 3, Agency.find(CNPJ).known_count
  end

  test "totals of an agency without open tenders are zero" do
    create_open_tender(proposals_close_at: 1.day.ago)

    agency = Agency.find(CNPJ)
    totals = agency.totals

    assert_equal [ 0, 0, 0, 1 ], [ totals.open_count, totals.open_value, totals.closing_this_week, agency.known_count ]
  end
end
