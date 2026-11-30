module StatisticsHelper
  WEEKDAYS = %w[ dom seg ter qua qui sex sáb ].freeze

  # A horizontal bar as inline SVG (no JavaScript, no inline styles), proportional to
  # value / max. Decorative: the numbers are next to it in the table.
  def stat_bar(value, max)
    width = max.to_f.positive? ? (value.to_f / max.to_f * 100).round(2) : 0
    tag.svg(class: "stat-bar", viewBox: "0 0 100 10", preserveAspectRatio: "none", aria: { hidden: true }, focusable: "false") do
      tag.rect(x: 0, y: 0, width: width, height: 10, rx: 1)
    end
  end

  def count_br(count)
    number_with_delimiter(count, delimiter: ".")
  end

  # "seg, 30/11"
  def short_day(date)
    "#{WEEKDAYS[date.wday]}, #{date.strftime("%d/%m")}"
  end
end
