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

  test "wins by weekday bars match the wins" do
    monday = Date.new(2026, 12, 21)
    wins = { counts: [ 4, 2, 0, 1, 3, 0, 0 ], max: 4 }

    html = Nokogiri::HTML5.fragment(
      render(partial: "life_points/stats_more_weekdays", locals: { weekday_wins: wins, days: (monday..monday + 6).to_a })
    )

    bars = html.css(".lp-stats-more-week-bars__track > .lp-stats-more-week-bars__bar")
    assert_equal [ "height: 100%;", "height: 50%;", "height: 25%;", "height: 75%;" ], bars.map { |bar| bar["style"] }
    assert_equal %w[4 2 1 3], bars.map { |bar| bar.text.strip }
    assert_equal 3, html.css(".lp-stats-more-week-bars__track > .lp-stats-week-bars__dot").size

    css = Rails.root.join("app/assets/tailwind/application.css").read
    refute_match(/flex:/, css[/^\.lp-stats-more-week-bars__bar\s*\{[^}]+\}/m])
  end

  test "best day says it looks at the last 4 weeks" do
    assert_equal 28, Stats::BattleWins::BEST_DAY_LOOKBACK_DAYS
    assert_equal "Your best day in the last 4 weeks: Wednesday", I18n.t("progress.stats.best_day", weekday: "Wednesday", locale: :en)
  end
end
