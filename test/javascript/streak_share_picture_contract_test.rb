# frozen_string_literal: true

require "test_helper"

# Source contracts for streak "Show it off" share picture (no Node runner in CI).
class StreakSharePictureContractTest < ActiveSupport::TestCase
  setup do
    @picture = Rails.root.join("app/javascript/lib/streak_share_picture.js").read
    @streak_js = Rails.root.join("app/javascript/controllers/streak_moment_controller.js").read
    @streak_erb = Rails.root.join("app/views/dashboard/_streak_moment.html.erb").read
    @sw = Rails.root.join("app/views/pwa/service-worker.js").read
  end

  test "drawing module uses 1080 x 1350 jpeg export" do
    assert_includes @picture, "export async function buildStreakSharePicture"
    assert_includes @picture, "const W = 1080"
    assert_includes @picture, "const H = 1350"
    assert_includes @picture, '"image/jpeg"'
    assert_includes @picture, "0.9"
    assert_includes @picture, "life-climb.jpg"
    assert_includes @picture, "await img.decode()"
    assert_includes @picture, 'loadFontSafely("900 184px Nunito")'
    assert_includes @picture, 'loadFontSafely("800 48px Nunito")'
    assert_includes @picture, "984"
  end

  test "picture is prepared when streak moment reveals" do
    reveal = @streak_js[/reveal\(\) \{[\s\S]*?\n  \}/]
    assert reveal.present?, "reveal() missing"
    assert_includes reveal, "prepareSharePicture()"
    assert_includes @streak_js, "buildStreakSharePicture"
    refute_includes reveal, "await buildStreakSharePicture"
  end

  test "share runs synchronously through native browser or clipboard fallback" do
    share = @streak_js[/share\(event\) \{[\s\S]*?\n  lockSharingForOneSecond\(/m]
    assert share.present?, "share(event) missing"

    refute_match(/\bawait\b/, share)

    assert_includes share, 'typeof window.LifeClimbNative?.sharePicture === "function"'
    assert_includes share, "LifeClimbNative.sharePicture"
    assert_includes share, "navigator.canShare?.({ files:"
    assert_includes share, 'error?.name === "AbortError"'
    assert_includes share, "fallbackShare(text)"

    fallback = @streak_js[/fallbackShare\(text\) \{[\s\S]*?\n  showShareNote\(/m]
    assert fallback.present?, "fallbackShare() missing"
    assert_includes fallback, "copiedNoteValue"
    assert_includes fallback, "shareFailedNoteValue"

    note = @streak_js[/showShareNote\(message\) \{[\s\S]*?\n  \}/m]
    assert note.present?, "showShareNote() missing"
    assert_includes note, "lp:short-note"
  end

  test "streak overlay exposes picture values without goal names" do
    assert_includes @streak_erb, "data-streak-moment-days-value"
    assert_includes @streak_erb, "data-streak-moment-mountain-src-value"
    assert_includes @streak_erb, "data-streak-moment-logo-src-value"
    assert_includes @streak_erb, "data-streak-moment-copied-note-value"
    assert_includes @streak_erb, "data-streak-moment-share-failed-note-value"
    assert_includes @streak_erb, 'streak_moment_target: "animal"'
    assert_includes @sw, 'CACHE_VERSION = "v53"'
  end
end
