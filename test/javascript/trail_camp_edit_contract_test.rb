# frozen_string_literal: true

require "test_helper"

class TrailCampEditContractTest < ActiveSupport::TestCase
  setup do
    @edit = Rails.root.join("app/javascript/controllers/trail_camp_edit_controller.js").read
    @add = Rails.root.join("app/javascript/controllers/trail_battle_add_controller.js").read
    @page = Rails.root.join("app/javascript/lib/page_over_camp.js").read
    @sheet = Rails.root.join("app/javascript/controllers/trail_camp_sheet_controller.js").read
    @feel = Rails.root.join("app/javascript/lib/camp_form_feel.js").read
    @plant = Rails.root.join("app/javascript/controllers/trail_canvas_controller.js").read
    @layout = Rails.root.join("app/views/layouts/application.html.erb").read
  end

  test "saving never reloads the page and a failed save keeps the text" do
    assert_no_match(/location\.reload|location\.href\s*=/, @edit)
    assert_match(/catch \(_error\) \{\s*this\.setSaving\(false\)\s*this\.showError\(this\.notSavedValue\)/, @edit)
  end

  test "a new camp that is not saved keeps its text, and one tap plants one camp" do
    assert_match(/catch \(_error\) \{[^}]*this\.showPlantError/, @plant)
    assert_includes @plant, "if (!this.isPlantOpen() || this._planting) return"
  end

  test "picking a tent for a new camp never repaints the camps on the map" do
    assert_no_match(/applyTrailAccentPreview/, @plant)
  end

  test "back closes the edit page or the add page before the camp underneath" do
    assert_includes @edit, "extends PageOverCamp"
    assert_includes @add, "extends PageOverCamp"
    assert_includes @page, 'this.element.dataset.ownsBack = "true"'
    assert_includes @sheet, 'if (document.querySelector("dialog[data-owns-back]")) return'
    assert_match(/setTimeout\(\(\) => this\.markCampStep\(\), 0\)/, @page)
  end

  test "a battle that is not saved keeps the page and the words, and never sends its own date" do
    assert_match(/catch \(_error\) \{\s*this\.setSaving\(false\)[^}]*this\.showAskError\(this\.notSavedValue\)\s*else this\.showError\(this\.notSavedValue\)/, @add)
    assert_no_match(/location\.reload|location\.href\s*=/, @add)
    assert_no_match(/scheduled_on|toISOString/, @add)
  end

  test "the date window is counted on the phone's own clock and never says late" do
    aim = Rails.root.join("app/javascript/lib/aim_date.js").read
    assert_no_match(/toISOString|getUTC/, aim)
    assert_includes aim, 'if (days < 0) return ""'
    assert_includes @edit, 'if (aim !== this._aim) body.set("aim_on", aim)'
  end

  test "edit and description both open the edit page" do
    assert_includes @sheet, "this.openCampEdit()"
    assert_includes @sheet, "this.openCampEdit({ more: true })"
  end

  test "the falling tent has its three sounds, can be skipped and respects less motion" do
    landing = Rails.root.join("app/javascript/lib/camp_landing.js").read
    names = landing.scan(/sound\("(\w+)"\)/).flatten
    assert_equal %w[camp_fall camp_land camp_sign], names
    names.each do |name|
      assert Rails.root.join("app/assets/sounds/#{name}.mp3").size.positive?, "missing #{name}.mp3"
      assert_match(/%w\[[^\]]*\b#{name}\b/, @layout)
    end
    scene = Rails.root.join("app/javascript/lib/camp_scene.js").read
    assert_includes scene, "prefersReducedMotion()"
    assert_includes scene, 'window.addEventListener("pointerdown", skip, true)'
    assert_includes scene, 'classList.remove("is-landing-camp", "is-landing-done")'
  end

  test "the first light has its two sounds and plays only when the first battle switched it on" do
    light = Rails.root.join("app/javascript/lib/camp_light.js").read
    names = light.scan(/sound\("(\w+)"\)/).flatten
    assert_equal %w[camp_spark camp_light], names
    names.each do |name|
      assert Rails.root.join("app/assets/sounds/#{name}.mp3").size.positive?, "missing #{name}.mp3"
      assert_match(/%w\[[^\]]*\b#{name}\b/, @layout)
    end
    assert_includes light, "openScene(root, campId)"
    assert_includes @sheet, "return lit && !this._litBefore"
  end

  test "the stars of the wins have three sounds, show a win once and never stop a tap" do
    stars = Rails.root.join("app/javascript/controllers/trail_stars_controller.js").read
    assert_includes stars, "sound(`win_star_${Math.min(index + 1, 3)}`)"
    (1..3).each do |number|
      assert Rails.root.join("app/assets/sounds/win_star_#{number}.mp3").size.positive?
      assert_match(/%w\[[^\]]*\bwin_star_#{number}\b/, @layout)
    end
    assert_includes stars, "prefersReducedMotion()"
    assert_includes stars, 'const SEEN_KEY = "lp-stars-seen"'
    assert_no_match(/preventDefault|stopPropagation/, stars)
  end

  test "every sound the camp pages play has a file in the sound list" do
    names = [ @edit, @plant, @feel ].join.scan(/sound\("(\w+)"\)/).flatten.uniq
    assert_equal %w[key page_close page_open tent_pick], names.sort
    names.each do |name|
      assert Rails.root.join("app/assets/sounds/#{name}.mp3").size.positive?, "missing #{name}.mp3"
      assert_match(/%w\[[^\]]*\b#{name}\b/, @layout)
    end
  end
end
