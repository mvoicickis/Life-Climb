# frozen_string_literal: true

require "test_helper"

class NewStart::GoalClearTest < ActiveSupport::TestCase
  test "unclear when there is no digit and it is not a starter idea" do
    assert NewStart::GoalClear.needed?("Get fit")
    assert NewStart::GoalClear.needed?("Be happy")
    assert NewStart::GoalClear.needed?("  get fit  ")
  end

  test "clear when the goal has a digit" do
    assert_not NewStart::GoalClear.needed?("Run a 10K")
    assert_not NewStart::GoalClear.needed?("Lose 5 kg")
    assert_not NewStart::GoalClear.needed?("Read 12 books")
  end

  test "clear when the goal is a starter idea, ignoring case" do
    assert_not NewStart::GoalClear.needed?("Learn English")
    assert_not NewStart::GoalClear.needed?("learn english")
    assert_not NewStart::GoalClear.needed?("Save for a trip")
    assert_not NewStart::GoalClear.needed?("Learn piano")
  end

  test "clear when the goal is Learn or Speak plus one language name" do
    assert_not NewStart::GoalClear.needed?("Learn Spanish")
    assert_not NewStart::GoalClear.needed?("speak italian")
    assert_not NewStart::GoalClear.needed?("Learn Latvian")
    assert NewStart::GoalClear.needed?("Learn a language")
    assert NewStart::GoalClear.needed?("Learn Spanish please")
  end

  test "blank words do not open the clear step" do
    assert_not NewStart::GoalClear.needed?("")
    assert_not NewStart::GoalClear.needed?("   ")
  end
end
