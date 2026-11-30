# Landing page of a state: /licitacoes/pe.
class StatesController < ApplicationController
  include LandingPage

  def show
    @state = params[:uf].upcase
    raise ActiveRecord::RecordNotFound, "Unknown state #{params[:uf].inspect}" unless BrazilianStates.valid?(@state)
    # One URL per page: /licitacoes/PE redirects to /licitacoes/pe.
    return redirect_to state_path(@state.downcase, page: params[:page]), status: :moved_permanently if params[:uf] != @state.downcase

    @state_name = BrazilianStates.name_for(@state)
    load_landing_page(states: [ @state ])
  end
end
