# Public statistics of the open tenders (/estatisticas), computed once a day.
class StatisticsController < ApplicationController
  allow_unauthenticated_access

  def show
    @statistics = Tenders::Statistics.cached
  end
end
