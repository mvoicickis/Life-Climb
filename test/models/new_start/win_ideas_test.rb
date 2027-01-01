# frozen_string_literal: true

require "test_helper"

class NewStart::WinIdeasTest < ActiveSupport::TestCase
  test "sport goals get the sport ideas" do
    %w[run running race marathon fit gym kg weight walk].each do |word|
      assert_equal "sport", NewStart::WinIdeas.group_for("Try #{word} today"), word
    end
    assert_equal "sport", NewStart::WinIdeas.group_for("Do push-ups")
    assert_equal "sport", NewStart::WinIdeas.group_for("RUN a 10K")
    assert_equal "sport", NewStart::WinIdeas.group_for("Lose 10kg")
    assert_equal ideas("sport"), NewStart::WinIdeas.for("Run a 10K")
  end

  test "language goals get the language ideas" do
    [ "Learn English", "speak Spanish", "German please", "a language" ].each do |goal|
      assert_equal "language", NewStart::WinIdeas.group_for(goal), goal
    end
    assert_equal ideas("language"), NewStart::WinIdeas.for("Learn English")
  end

  test "money goals get the money ideas" do
    %w[save money trip travel buy debt].each do |word|
      assert_equal "money", NewStart::WinIdeas.group_for("I want to #{word}"), word
    end
    assert_equal "money", NewStart::WinIdeas.group_for("Save 10k")
    assert_equal ideas("money"), NewStart::WinIdeas.for("Save for a trip")
  end

  test "book goals get the book ideas" do
    assert_equal "books", NewStart::WinIdeas.group_for("Read more")
    assert_equal "books", NewStart::WinIdeas.group_for("One book")
    assert_equal "books", NewStart::WinIdeas.group_for("12 books")
    assert_equal ideas("books"), NewStart::WinIdeas.for("Read 12 books")
  end

  test "music goals get the music ideas" do
    %w[piano guitar sing music].each do |word|
      assert_equal "music", NewStart::WinIdeas.group_for("Learn #{word}"), word
    end
    assert_equal ideas("music"), NewStart::WinIdeas.for("Learn piano")
  end

  test "other goals get the default ideas" do
    assert_equal "other", NewStart::WinIdeas.group_for("Be happy")
    assert_equal "other", NewStart::WinIdeas.group_for("Open a brunch place")
    assert_equal "other", NewStart::WinIdeas.group_for("Gonna have 10k followers")
    assert_equal ideas("other"), NewStart::WinIdeas.for("Be happy")
  end

  private

  def ideas(group)
    NewStart::WinIdeas.ideas_for(group)
  end
end
