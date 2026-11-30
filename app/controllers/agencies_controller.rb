# Public page of a public agency ("órgão", /orgaos/:cnpj): who it is, its totals and its
# tenders open for proposals, closest deadline first.
class AgenciesController < ApplicationController
  PER_PAGE = 25

  allow_unauthenticated_access

  def show
    @agency = Agency.find(params[:cnpj])
    @totals = @agency.totals
    @total_pages = [ (@totals.open_count.to_f / PER_PAGE).ceil, 1 ].max
    @page = params[:page].to_i.clamp(1, @total_pages)
    @tenders = @agency.open_tenders.order(:proposals_close_at, :id).limit(PER_PAGE).offset((@page - 1) * PER_PAGE).to_a
    @watched_tender_ids = watched_tender_ids(@tenders)
  end
end
