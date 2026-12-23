# frozen_string_literal: true

require "test_helper"

class TrailCampEditContractTest < ActiveSupport::TestCase
  setup do
    @edit = Rails.root.join("app/javascript/controllers/trail_camp_edit_controller.js").read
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

  test "back closes the edit page before the camp underneath" do
    assert_includes @edit, 'this.element.dataset.ownsBack = "true"'
    assert_includes @sheet, 'if (document.getElementById("trail-camp-edit")?.dataset.ownsBack) return'
    assert_match(/setTimeout\(\(\) => this\.markCampStep\(\), 0\)/, @edit)
  end

  test "edit and description both open the edit page" do
    assert_includes @sheet, "this.openCampEdit()"
    assert_includes @sheet, "this.openCampEdit({ more: true })"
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
