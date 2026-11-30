# A public agency ("órgão") identified by its CNPJ. There is no agencies table: the name
# and the other attributes come from the agency's tenders (the one updated last on the
# PNCP wins), so the page always shows what the PNCP published most recently.
#
#   agency = Agency.find("00000000000191")   # raises ActiveRecord::RecordNotFound
#   agency.open_tenders                       # => relation of its tenders open for proposals
#   agency.totals.open_count
class Agency
  Totals = Data.define(:open_count, :open_value, :closing_this_week, :known_count)

  attr_reader :cnpj, :name, :sphere, :power, :city, :state

  class << self
    def find(cnpj)
      find_by_cnpj(cnpj) || raise(ActiveRecord::RecordNotFound.new("Agency not found", name))
    end

    def find_by_cnpj(cnpj)
      cnpj = normalize_cnpj(cnpj)
      return unless valid_cnpj?(cnpj)

      latest = Tender.where(agency_cnpj: cnpj).order(Arel.sql("source_updated_at DESC NULLS LAST"), id: :desc).first
      return unless latest

      city, state = main_location(cnpj)
      new(cnpj: cnpj, name: latest.agency_name, sphere: latest.agency_sphere, power: latest.agency_power, city: city, state: state)
    end

    # "00.000.000/0001-91" => "00000000000191"
    def normalize_cnpj(cnpj)
      cnpj.to_s.delete("^0-9")
    end

    def valid_cnpj?(cnpj)
      cnpj.to_s.match?(/\A\d{14}\z/)
    end

    private
      # Agencies buy through units in several cities: the city/UF of most of their tenders.
      def main_location(cnpj)
        Tender.where(agency_cnpj: cnpj).where.not(state: nil)
          .group(:city, :state).order(Arel.sql("COUNT(*) DESC"), :state, :city).limit(1).count.keys.first
      end
  end

  def initialize(cnpj:, name: nil, sphere: nil, power: nil, city: nil, state: nil)
    @cnpj = cnpj
    @name = name.presence || "Órgão sem nome informado"
    @sphere = sphere
    @power = power
    @city = city
    @state = state
  end

  def tenders
    Tender.where(agency_cnpj: cnpj)
  end

  def open_tenders
    tenders.open_for_proposals
  end

  def totals
    @totals ||= begin
      open_count, open_value = open_tenders.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(estimated_value), 0)"))
      Totals.new(open_count: open_count, open_value: open_value, closing_this_week: tenders.closing_within(7).count,
                 known_count: tenders.count)
    end
  end

  def to_param
    cnpj
  end
end
