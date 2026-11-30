module Tenders
  # Counts and estimated value of a relation of tenders open for proposals (landing pages,
  # agency pages). Confidential estimates are published as 0, so they add nothing to the sum.
  #
  #   Tenders::Totals.of(Tenders::Search.new(states: "PE").scope)
  #   # => #<data Tenders::Totals open_count=12, open_value=0.15e7, closing_this_week=3>
  Totals = Data.define(:open_count, :open_value, :closing_this_week) do
    def self.of(open_tenders)
      open_count, open_value = open_tenders.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(tenders.estimated_value), 0)"))
      new(open_count: open_count, open_value: open_value, closing_this_week: open_tenders.closing_within(7).count)
    end
  end
end
