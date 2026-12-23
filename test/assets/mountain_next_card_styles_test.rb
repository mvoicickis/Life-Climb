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
end
