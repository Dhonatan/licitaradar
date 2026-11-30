# XML sitemaps for search engines (https://www.sitemaps.org/protocol.html):
#
# - /sitemap.xml: sitemap index listing the files below;
# - /sitemaps/paginas.xml: home, statistics, state and niche landing pages;
# - /sitemaps/orgaos-N.xml: agencies with open tenders;
# - /sitemaps/licitacoes-N.xml: tenders open for proposals (closed ones are left out).
#
# The protocol allows 50,000 URLs per file; files here have at most URLS_PER_FILE.
class SitemapsController < ApplicationController
  URLS_PER_FILE = 10_000

  allow_unauthenticated_access
  before_action { expires_in 1.hour, public: true }

  def index
    @files = [ "paginas" ] +
      numbered_files("orgaos", open_tenders_with_agency.distinct.count(:agency_cnpj)) +
      numbered_files("licitacoes", Tender.open_for_proposals.count)
  end

  def show
    kind, number = params[:name].split("-")
    offset = ([ number.to_i, 1 ].max - 1) * URLS_PER_FILE

    case kind
    when "orgaos"
      @agencies = open_tenders_with_agency.group(:agency_cnpj).order(:agency_cnpj).offset(offset).limit(URLS_PER_FILE)
        .pluck(:agency_cnpj, Arel.sql("MAX(tenders.source_updated_at)"))
      @agencies.empty? ? head(:not_found) : render(:agencies)
    when "licitacoes"
      @tenders = Tender.open_for_proposals.select(:id, :object_description, :source_updated_at)
        .order(:id).offset(offset).limit(URLS_PER_FILE).to_a
      @tenders.empty? ? head(:not_found) : render(:tenders)
    else
      render :pages
    end
  end

  private
    # Agency pages need the 14 CNPJ digits (see Agency.valid_cnpj?).
    def open_tenders_with_agency
      Tender.open_for_proposals.where("tenders.agency_cnpj ~ '^[0-9]{14}$'")
    end

    def numbered_files(prefix, count)
      (1..(count.to_f / URLS_PER_FILE).ceil).map { |number| "#{prefix}-#{number}" }
    end
end
