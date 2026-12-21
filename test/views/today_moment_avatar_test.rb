# frozen_string_literal: true

require "test_helper"

class TodayMomentAvatarTest < ActionView::TestCase
  setup do
    @user = users(:one)
    @user.update!(avatar_key: "fox")
    user = @user
    view.define_singleton_method(:current_user) { user }
  end

  test "fox avatar shows in the finale and camp-finished moment" do
    finale = Today::FinaleMoment::Result.new(
      battles_today: 5,
      goal_title: "Run a marathon",
      camp_current: 2,
      camp_total: 4,
      camp_fill: 0.5,
      share_text: "share"
    )
    finale_html = render(partial: "dashboard/today_finale", locals: { finale: finale })
    finale_node = Nokogiri::HTML.fragment(finale_html).at_css(".lp-today-finale")
    finale_src = finale_node.at_css("img.lp-today-finale__animal")["src"].to_s
    assert_match(%r{avatars/fox}, finale_src)

    camp_html = render(
      partial: "dashboard/today_camp_finished_moment",
      locals: {
        camp_name: "Camp 2",
        battles_won: 5,
        days_climbed: 3,
        camps_done: 2,
        camps_total: 4
      }
    )
    camp_node = Nokogiri::HTML.fragment(camp_html).at_css("#today-camp-finished-moment")
    camp_src = camp_node.at_css("img.lp-today-top__animal-img")["src"].to_s
    assert_match(%r{avatars/fox}, camp_src)
  end
end
