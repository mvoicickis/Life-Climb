# frozen_string_literal: true

require "test_helper"

class MountainTrailCampSheetStylesTest < ActiveSupport::TestCase
  setup do
    @css = Rails.root.join("app/assets/stylesheets/mountain_trail.css").read
    @app_css = Rails.root.join("app/assets/tailwind/application.css").read
  end

  test "camp sheet panel is see-through while body stays transparent" do
    panel_block = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__panel\s*\{[^}]+\}/m]
    assert panel_block, "expected v4 camp sheet panel block"
    assert_match(/background:\s*transparent/, panel_block)
    refute_match(/background:\s*var\(--lp-paper-soft\)/, panel_block)

    camp_bg = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__camp-bg\s*\{[^}]+\}/m]
    assert camp_bg, "expected v4 camp photo layer block"
    assert_match(/opacity:\s*1/, camp_bg)

    body_block = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__body\s*\{[^}]+\}/m]
    assert body_block, "expected v4 camp sheet body block"
    assert_match(/background:\s*transparent/, body_block)
  end

  test "camp sheet text chrome uses opaque paper-soft without header supports glass" do
    header_block = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__header\s*\{[^}]+\}/m]
    assert header_block, "expected v4 camp sheet header block"
    assert_match(/background:\s*var\(--lp-paper-soft\)/, header_block)
    refute_match(
      /@supports[^{]+\{[^}]*\.lp-trail\.is-v4 \.lp-trail-sheet__header\s*\{/m,
      @css
    )

    open_row = @css[/\.lp-trail\.is-v4 \.lp-trail-battles__row\.is-open[\s\S]*?background:\s*var\(--lp-surface\)/m]
    assert open_row, "expected opaque camp battle rows on surface"

    base_row = @css[
      /\.lp-trail\.is-v4 \.lp-trail-base-sheet \.lp-trail-battles__row\.is-check[\s\S]*?background:\s*var\(--lp-paper-soft\)/m
    ]
    assert base_row, "expected base camp daily row block"

    idle = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-idle\s*\{[^}]+\}/m]
    assert idle, "expected camp idle card block"
    assert_match(/background:\s*var\(--lp-surface\)/, idle)

    composer = @css[/\.lp-trail\.is-v4 \.lp-trail-battles__composer-form\s*\{[^}]+\}/m]
    assert composer, "expected composer form block"
    assert_match(/background:\s*var\(--lp-paper-soft\)/, composer)
  end

  test "an open camp stands on the mountain photo, base camp and the first camp do not" do
    camp = Rails.root.join("app/assets/stylesheets/camp_screen.css").read
    assert_includes @app_css, "camp_screen.css"
    assert_match(/var\(--lp-arrange-day\)/, camp)
    assert_match(/var\(--lp-arrange-night\)/, camp)
    camp.scan(/^[^\n]*\.is-camp-screen/).each { |rule| assert_includes rule, ":not(.is-first-camp-reveal)" }
    refute_match(/#dc2626|\bred\b/, camp)
  end

  test "the won and undo bar of a camp is solid, so the won row never shines through" do
    camp = Rails.root.join("app/assets/stylesheets/camp_screen.css").read
    toast = camp[/\.is-camp-screen \.lp-trail-battles__win-toast \{[^}]+\}/]
    assert toast, "expected the win toast block of the camp screen"
    assert_match(/background: #fff;/, toast)
    menu = camp[/\.lp-trail-sheet__camp-menu \.lp-climb-path__menu \{[^}]+\}/]
    assert menu, "expected the menu block of the camp screen"
    assert_match(/background: #fff;/, menu)

    sheet = camp[/\.lp-trail-sheet:not\(\[hidden\]\):has\(> \.is-camp-screen\) \{[^}]+\}/]
    assert sheet, "expected the sheet behind the camp screen"
    assert_match(/background: none;/, sheet)

    script = Rails.root.join("app/javascript/controllers/plan_card_menu_controller.js").read
    assert_operator script.index('menu.style.position = "fixed"'), :<, script.index("this.buttonTarget.getBoundingClientRect()"),
                    "the menu must leave the row before its button is measured"
  end

  test "lp-frost uses solid surface by default with glass only in supports" do
    assert_match(
      /\.lp-frost\s*\{\s*background:\s*var\(--lp-surface\);\s*\}/,
      @app_css
    )
    refute_match(
      /@supports not \(backdrop-filter: blur\(1px\)\)/,
      @app_css
    )
  end

  test "the number window has one green button and never red" do
    window = @app_css[/\/\* "How many pages today\?"[\s\S]*?(?=\.lp-rpg-float-create__field)/]
    assert window, "expected the number window block"
    assert_match(/margin-bottom: var\(--lp-keyboard, 0px\)/, window)
    refute_match(/#dc2626|\bred\b/, window)
    refute_match(/lp-trail-log/, @css)
  end

  test "no media query narrows camp sheet panel below full width" do
    refute_match(
      /@media[^{]*\{[\s\S]*?\.lp-trail-sheet__panel[\s\S]*?max-width:\s*28rem/m,
      @css
    )
    refute_match(
      /@media[^{]*\{[\s\S]*?\.lp-trail-sheet__panel[\s\S]*?min\(100%\s*-\s*2rem/m,
      @css
    )

    panel_blocks = @css.scan(/\.lp-trail\.is-v4 \.lp-trail-sheet__panel\s*\{[^}]+\}/m)
    assert panel_blocks.any? { |block| block.match?(/width:\s*100%/) && block.match?(/max-width:\s*100%/) },
           "expected v4 camp sheet panel to use full width"
  end

  test "camp sheet panel uses shared viewport variables and full height" do
    assert_includes @css, "--lp-dash-nav-chrome"
    assert_includes @css, "--lp-sheet-vh"
    assert_includes @css, "--lp-keyboard-inset"
    assert_match(/--lp-sheet-vh:\s*calc\(100dvh\s*-\s*var\(--lp-dash-nav-chrome\)\)/, @css)
    assert_includes @css, "max-height: var(--lp-sheet-vh, 100dvh)"
    assert_includes @css, "height: var(--lp-sheet-vh, 100dvh)"
    refute_match(
      /\.lp-trail\.is-v4\.is-first-camp-reveal \.lp-trail-sheet__panel[\s\S]*?max-height:\s*82%/,
      @css
    )
  end

  test "camp sheet open does not hide dash nav" do
    refute_match(
      /body:has\(\.lp-trail\.is-v4 \.lp-trail-sheet\.is-open\) \.lp-dash-nav\s*\{[^}]*visibility:\s*hidden/m,
      @css,
      "open camp sheet must not hide the whole bottom nav"
    )
  end

  test "camp sheet open hides plant fab only" do
    assert_match(
      /body:has\(\.lp-trail\.is-v4 \.lp-trail-sheet\.is-open\) \.lp-dash-nav__fab\[aria-label\][\s\S]*?visibility:\s*hidden/m,
      @css,
      "expected plant FAB hide while camp sheet is open"
    )
  end

  test "keyboard open hides dash nav via body class" do
    assert_match(
      /body\.is-trail-camp-sheet-keyboard-open \.lp-dash-nav\s*\{[^}]*visibility:\s*hidden/m,
      @css,
      "expected keyboard body class to hide bottom nav"
    )
  end

  test "open camp sheet masks map with paper-soft and stage pins photo" do
    open_sheet = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet\.is-open[\s\S]*?\}/m]
    assert open_sheet, "expected v4 open camp sheet block"
    assert_match(/bottom:\s*var\(--lp-dash-nav-chrome\)/, open_sheet)
    assert_match(/background:\s*var\(--lp-paper-soft\)/, open_sheet)

    stage = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__stage\s*\{[^}]+\}/m]
    assert stage, "expected v4 camp sheet stage block"
    assert_match(/overflow:\s*hidden/, stage)
    assert_match(/min-height:\s*0/, stage)

    camp_bg = @css[/\.lp-trail\.is-v4 \.lp-trail-sheet__camp-bg\s*\{[^}]+\}/m]
    assert_match(/background:\s*var\(--lp-paper-soft\)/, camp_bg)
  end

  test "finish camp overlay passes pointer events to card only" do
    finish = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-finish\s*\{[^}]+\}/m]
    assert finish, "expected finish camp overlay block"
    assert_match(/pointer-events:\s*none/, finish)
    assert_match(/z-index:\s*2/, finish)
    assert_match(/padding-inline:\s*var\(--lp-space-4,\s*1rem\)/, finish)

    card = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-finish__card\s*\{[^}]+\}/m]
    assert card, "expected finish camp card block"
    assert_match(/pointer-events:\s*auto/, card)
    assert_match(/^\s*width:\s*100%;/m, card)

    idle_on_finish = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-finish \.lp-trail-camp-idle\s*\{[^}]+\}/m]
    assert idle_on_finish, "expected finish overlay idle card width override"
    assert_match(/^\s*width:\s*auto;/m, idle_on_finish)
    refute_match(/^\s*width:\s*100%;/m, idle_on_finish)
  end

  test "completed card next camp label ellipsizes on one line" do
    cta_text = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-finish__cta-text\s*\{[^}]+\}/m]
    assert cta_text, "expected finish camp cta text block"
    assert_match(/text-overflow:\s*ellipsis/, cta_text)
    assert_match(/white-space:\s*nowrap/, cta_text)

    undo = @css[/\.lp-trail\.is-v4 \.lp-trail-camp-finish__undo\s*\{[^}]+\}/m]
    assert undo, "expected finish camp undo button block"
  end

  test "finish card open hides duplicate add battle pill" do
    rule = @css[
      /\.lp-trail\.is-v4 \.lp-trail-sheet__panel\.is-finish-card-open \.lp-trail-battles__composer-trigger\s*\{[^}]+\}/m
    ]
    assert rule, "expected is-finish-card-open composer trigger hide rule"
    assert_match(/display:\s*none/, rule)
  end

  test "finish card open hides body idle scroll not finish overlay card" do
    rule = @css[
      /\.lp-trail\.is-v4 \.lp-trail-sheet__panel\.is-finish-card-open \.lp-trail-sheet__body \.lp-trail-battles__scroll\.is-idle\s*\{[^}]+\}/m
    ]
    assert rule, "expected is-finish-card-open body idle scroll hide rule"
    assert_match(/display:\s*none/, rule)

    refute_match(
      /\.lp-trail\.is-v4 \.lp-trail-sheet__panel\.is-finish-card-open \.lp-trail-camp-idle\s*\{/,
      @css
    )
  end

  test "open battle row body flexes without width 100 percent" do
    body_rule = @css[/\.lp-trail\.is-v4 \.lp-trail-battles__row\.is-open \.lp-trail-battles__body\s*\{[^}]+\}/m]
    assert body_rule, "expected open battle row body block"
    assert_match(/flex:\s*1/, body_rule)
    assert_match(/min-width:\s*0/, body_rule)
    refute_match(/width:\s*100%/, body_rule)
  end

  test "camp sheet backdrop is non-interactive when full height" do
    assert_includes @css, ".lp-trail.is-v4 .lp-trail-sheet__backdrop"
    assert_includes @css, "pointer-events: none"
  end

  test "fogged camps stay tappable without pointer-events none on the button" do
    fog = @css[/\.lp-trail-camp\.is-fogged\s*\{[^}]+\}/m]
    assert fog, "expected .lp-trail-camp.is-fogged block"
    refute_match(/pointer-events:\s*none/, fog)
  end

  test "base camp basics rows and dock composer use opaque paper-soft cards" do
    assert_match(
      /\.lp-trail\.is-v4 \.lp-trail-base-sheet \.lp-trail-battles__row\.is-basics[\s\S]*?background:\s*var\(--lp-paper-soft\)/m,
      @css
    )

    base_composer = @css[
      /\.lp-trail\.is-v4 \.lp-trail-base-sheet \.lp-trail-battles__composer\.is-dock\s*\{[^}]+\}/m
    ]
    assert base_composer, "expected v4 base camp dock composer block"
    assert_match(/background:\s*var\(--lp-paper-soft\)/, base_composer)

    section_label = @css[/\.lp-trail-base-sheet__section-label\s*\{[^}]+\}/m]
    assert section_label, "expected base camp section label block"
    assert_match(/color:\s*var\(--lp-ink\)/, section_label)
    assert_match(/text-shadow:[\s\S]*var\(--lp-paper\)/, section_label)
    refute_match(/text-transform:\s*uppercase/, section_label)
    refute_match(/background:/, section_label)
  end

  test "the other camps are quiet, and the plus is green only without a camp" do
    quiet = Rails.root.join("app/assets/stylesheets/quiet_mountain.css").read
    assert_match(/:not\(\.is-current, \.is-in-scene, \.is-done\) \.lp-trail-camp__peg-visual \{\s*scale: 0\.72;/, quiet)
    assert_match(/:not\(\.is-current\) \.lp-trail-camp__status \{\s*display: none;/, quiet)
    assert_match(/body:has\(\.lp-trail\.is-v4 \.lp-trail-camp\.is-map-tent\) \.lp-dash-nav__fab \{/, quiet)
    assert_includes Rails.root.join("app/assets/tailwind/application.css").read, "quiet_mountain.css"
  end
end
