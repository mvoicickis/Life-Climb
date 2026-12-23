# frozen_string_literal: true

require "test_helper"

class MountainNextCardStylesTest < ActiveSupport::TestCase
  setup do
    @css = Rails.root.join("app/assets/stylesheets/mountain_trail.css").read
  end

  test "a long battle name gets two lines" do
    title = @css[/^\.lp-trail-base-card__title\s*\{[^}]+\}/m]

    assert_match(/-webkit-line-clamp:\s*2/, title)
    refute_match(/white-space:\s*nowrap/, title)
  end

  test "the card grows with its text" do
    main = @css[/^\.lp-trail-base-card__main\s*\{[^}]+\}/m]

    refute_match(/max-height/, main)
    assert_match(/min-height:\s*3rem/, main)
  end

  test "the photo keeps its size and the card fills the space below it" do
    surface = @css[/\.lp-trail\.is-v4 \.lp-trail__surface\s*\{[^}]+\}/m]
    dock = @css[/\.lp-trail\.is-v4 \.lp-trail__dock\s*\{[^}]+\}/m]

    assert_match(/flex:\s*none/, surface)
    assert_match(/flex:\s*1 0 auto/, dock)
  end

  test "the card sticks above the tabs so the next step is never hidden" do
    dock = @css[/\.lp-trail\.is-v4 \.lp-trail__dock\s*\{[^}]+\}/m]

    assert_match(/position:\s*sticky/, dock)
    assert_match(/bottom:\s*0;/, dock)
    assert_match(/background:\s*transparent/, dock)
  end

  test "the planet hides while the New camp page is open" do
    rule = @css[/:has\(\.lp-trail-plant\.is-open\) \.lp-trail__my-world-corner\s*\{[^}]+\}/m]

    assert_match(/visibility:\s*hidden/, rule)
  end
end
