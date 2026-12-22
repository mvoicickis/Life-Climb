# frozen_string_literal: true

require "test_helper"

class LpDashNavStylesTest < ActiveSupport::TestCase
  setup do
    @mountain_css = Rails.root.join("app/assets/stylesheets/mountain_trail.css").read
    @app_css = Rails.root.join("app/assets/tailwind/application.css").read
  end

  test "v4 tab bar is solid surface with hairline border and no glass effects" do
    bar = @mountain_css[/\.lp-dash-nav\.is-v4\s*\{[^}]+\}/m]
    assert bar, "expected .lp-dash-nav.is-v4 block"

    assert_match(/background:\s*var\(--lp-surface\)/, bar)
    assert_match(/border-top:\s*1px solid var\(--lp-border\)/, bar)
    refute_match(/backdrop-filter/, bar)
    refute_match(/box-shadow/, bar)
  end

  test "v4 tab link colour snaps with no fade" do
    link = @mountain_css[/\.lp-dash-nav\.is-v4 \.lp-dash-nav__link\s*\{[^}]+\}/m]
    assert link, "expected v4 tab link block"
    refute_match(/transition:\s*color 160ms/, link)
    refute_match(/color 160ms/, link)
    assert_match(/transition:\s*transform/, link)
  end

  test "v4 active tab has ink label and bordered square marker" do
    active = @mountain_css[/\.lp-dash-nav\.is-v4 \.lp-dash-nav__link\.is-active\s*\{[^}]+\}/m]
    assert active, "expected v4 active link block"

    assert_match(/color:\s*var\(--lp-ink\)/, active)
    assert_match(/font-weight:\s*800/, active)
    assert_match(/background:\s*transparent/, active)

    square = @mountain_css[/\.lp-dash-nav\.is-v4 \.lp-dash-nav__link\.is-active::before\s*\{[^}]+\}/m]
    assert square, "expected active tab square marker"
    assert_match(/border:\s*2px solid color-mix/, square)
    assert_match(/var\(--lp-muted\)/, square)
    assert_match(/var\(--lp-border\)/, square)
    assert_match(/var\(--lp-surface\)/, square)
    refute_match(/#[0-9a-fA-F]{3,8}/, square)
  end

  test "v4 tab icons use one picker token per tab" do
    assert_match(
      /\.lp-dash-nav\.is-v4 \.lp-dash-nav__link--today \.lp-dash-nav__icon\s*\{[^}]*var\(--lp-picker-amber\)/m,
      @mountain_css
    )
    assert_match(
      /\.lp-dash-nav\.is-v4 \.lp-dash-nav__link--mountain \.lp-dash-nav__icon\s*\{[^}]*var\(--lp-picker-green\)/m,
      @mountain_css
    )
    assert_match(
      /\.lp-dash-nav\.is-v4 \.lp-dash-nav__link--journey \.lp-dash-nav__icon\s*\{[^}]*var\(--lp-picker-blue\)/m,
      @mountain_css
    )
    assert_match(
      /\.lp-dash-nav\.is-v4 \.lp-dash-nav__link--you \.lp-dash-nav__icon\s*\{[^}]*var\(--lp-picker-purple\)/m,
      @mountain_css
    )
  end

  test "global dash nav active rule does not set a green background" do
    global_active = @app_css[/\.lp-dash-nav__link\.is-active\s*\{[^}]+\}/m]
    assert global_active, "expected global .lp-dash-nav__link.is-active block"
    refute_match(/background:/, global_active)
  end

  test "mountain FAB uses green fill surface ring and card shadow" do
    fab = @mountain_css[/\.lp-dash-nav__fab\s*\{[^}]+\}/m]
    assert fab, "expected .lp-dash-nav__fab block"

    assert_match(/background:\s*var\(--lp-green\)/, fab)
    assert_match(/0 0 0 5px var\(--lp-surface\)/, fab)
    assert_match(/var\(--lp-shadow-card\)/, fab)
    refute_match(/linear-gradient/, fab)
  end

  test "v4 tab bar is four equal columns unless the plant slot is present" do
    bar = @mountain_css[/\.lp-dash-nav\.is-v4\s*\{[^}]+\}/m]
    assert_match(/grid-template-columns:\s*repeat\(4,\s*minmax\(0,\s*1fr\)\)/, bar)

    with_slot = @mountain_css[/\.lp-dash-nav\.is-v4:has\(\.lp-dash-nav__fab-slot\)\s*\{[^}]+\}/m]
    assert with_slot, "expected fab-slot grid rule"
    assert_match(/grid-template-columns:\s*1fr 1fr auto 1fr 1fr/, with_slot)
  end

  test "v4 phone shell uses paper behind reserved nav band" do
    shell = @mountain_css[/\.lp-rpg\.is-v4-phone\s*\{[^}]+\}/m]
    assert shell, "expected .lp-rpg.is-v4-phone block"
    assert_match(/background:\s*var\(--lp-paper\)/, shell)
    refute_match(/#0b120e/, shell)
  end
end
