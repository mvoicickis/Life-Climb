# frozen_string_literal: true

require "test_helper"

class StatsWeekBarsTest < ActionView::TestCase
  helper LifePointsHelper

  test "days with wins get a bar and days without wins get a dot" do
    monday = Date.new(2026, 12, 21)
    week = { total: 10, counts: [ 4, 2, 0, 1, 3, 0, 0 ], days: (monday..monday + 6).to_a }

    html = Nokogiri::HTML5.fragment(
      render(partial: "life_points/stats_this_week", locals: { week: week, best_weekday: nil })
    )

    bars = html.css(".lp-stats-week-bars__track > .lp-stats-week-bars__bar")
    assert_equal [ "height: 100%;", "height: 50%;", "height: 25%;", "height: 75%;" ], bars.map { |bar| bar["style"] }
    assert_equal 3, html.css(".lp-stats-week-bars__track > .lp-stats-week-bars__dot").size
  end

  test "the column has a height so bar percentages work" do
    css = Rails.root.join("app/assets/tailwind/application.css").read

    assert_match(/height:\s*100%/, css[/^\.lp-stats-week-bars__col\s*\{[^}]+\}/m])
    assert_match(/flex:\s*1;/, css[/^\.lp-stats-week-bars__track\s*\{[^}]+\}/m])
  end
end
