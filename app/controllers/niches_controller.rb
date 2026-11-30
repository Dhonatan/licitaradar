# Landing page of a niche from config/niches.yml: /nichos/eventos.
class NichesController < ApplicationController
  include LandingPage

  def show
    @niche = Niche.find(params[:slug]) || raise(ActiveRecord::RecordNotFound, "Unknown niche #{params[:slug].inspect}")
    load_landing_page(niche: @niche.slug)
  end
end
