# frozen_string_literal: true

require "test_helper"

class NewStart::WinIdeasTest < ActiveSupport::TestCase
  test "love goals get the love ideas" do
    %w[relationship marriage wife husband].each do |word|
      assert_equal "love", NewStart::WinIdeas.group_for("My #{word}"), word
    end
    assert_equal "love", NewStart::WinIdeas.group_for("More time with family")
    assert_equal "love", NewStart::WinIdeas.group_for("Call Mom 20 times")
    assert_equal "love", NewStart::WinIdeas.group_for("Meet friends 12 times")
    assert_equal "love", NewStart::WinIdeas.group_for("Save my marriage")
    assert_equal ideas("love"), NewStart::WinIdeas.for("Go on 12 dates")
  end

  test "find love goals get the find love ideas" do
    assert_equal "find_love", NewStart::WinIdeas.group_for("Find love")
    assert_equal "find_love", NewStart::WinIdeas.group_for("Find a husband")
    assert_equal "find_love", NewStart::WinIdeas.group_for("Love")
    assert_equal "find_love", NewStart::WinIdeas.group_for("Girlfriend")
    assert_equal "find_love", NewStart::WinIdeas.group_for("My dates")
    assert_equal ideas("find_love"), NewStart::WinIdeas.for("Find a husband")
  end

  test "fit goals get the fit ideas" do
    %w[run running race marathon fit gym kg weight walk muscle muscles healthy shape].each do |word|
      assert_equal "fit", NewStart::WinIdeas.group_for("Try #{word} today"), word
    end
    assert_equal "fit", NewStart::WinIdeas.group_for("Do push-ups")
    assert_equal "fit", NewStart::WinIdeas.group_for("RUN a 10K")
    assert_equal "fit", NewStart::WinIdeas.group_for("Lose 10kg")
    assert_equal "fit", NewStart::WinIdeas.group_for("Exercise more")
    assert_equal ideas("fit"), NewStart::WinIdeas.for("Run a 10K")
  end

  test "language goals get the language ideas" do
    [ "Learn English", "speak Spanish", "German please", "a language", "Learn languages" ].each do |goal|
      assert_equal "language", NewStart::WinIdeas.group_for(goal), goal
    end
    NewStart.language_names.each do |name|
      assert_equal "language", NewStart::WinIdeas.group_for("Learn #{name}"), name
    end
    assert_equal ideas("language"), NewStart::WinIdeas.for("Learn English")
    assert_equal ideas("language"), NewStart::WinIdeas.for("Learn Italian")
  end

  test "trip goals get the trip ideas" do
    %w[trip travel buy].each do |word|
      assert_equal "trip", NewStart::WinIdeas.group_for("I want to #{word}"), word
    end
    assert_equal "trip", NewStart::WinIdeas.group_for("Save for a trip")
    assert_equal "trip", NewStart::WinIdeas.group_for("Save money to buy a car")
    assert_equal "trip", NewStart::WinIdeas.group_for("Book a flight")
    assert_equal ideas("trip"), NewStart::WinIdeas.for("Save for a trip")
    assert_equal [ "Put 1 coin in a jar", "Write down the price", "Find a photo of it" ], ideas("trip").map { |idea| idea[:words] }
  end

  test "money goals get the money ideas" do
    %w[save money saving savings].each do |word|
      assert_equal "money", NewStart::WinIdeas.group_for("I want to #{word}"), word
    end
    assert_equal "money", NewStart::WinIdeas.group_for("Save 10k")
    assert_equal "money", NewStart::WinIdeas.group_for("Save 1,000")
    assert_equal "debt", NewStart::WinIdeas.group_for("Pay off 500")
    assert_equal ideas("money"), NewStart::WinIdeas.for("Save money")
    assert_equal [ "Put 1 coin in a jar", "See how much you have now", "Write down one thing you bought" ], ideas("money").map { |idea| idea[:words] }
  end

  test "book goals get the book ideas" do
    assert_equal "books", NewStart::WinIdeas.group_for("Read more")
    assert_equal "books", NewStart::WinIdeas.group_for("Read more books")
    assert_equal "books", NewStart::WinIdeas.group_for("12 books")
    assert_equal ideas("books"), NewStart::WinIdeas.for("Read 12 books")
  end

  test "music goals get the music ideas" do
    %w[piano guitar sing music].each do |word|
      assert_equal "music", NewStart::WinIdeas.group_for("Learn #{word}"), word
    end
    assert_equal "music", NewStart::WinIdeas.group_for("Write a song")
    assert_equal ideas("music"), NewStart::WinIdeas.for("Learn piano")
  end

  test "named goals find the lists from the prompt" do
    {
      "Find a husband" => "find_love",
      "Love" => "find_love",
      "Girlfriend" => "find_love",
      "Wife" => "love",
      "Save my marriage" => "love",
      "Spend more time with family" => "love",
      "Fall in love with my wife again" => "love",
      "Get a job I love" => "job",
      "Find job" => "job",
      "Find partner" => "find_love",
      "Write book" => "write",
      "Money" => "money",
      "Make more money" => "earn",
      "Save my business" => "business",
      "Write a song" => "music",
      "Write a book" => "write",
      "Read more books" => "books",
      "Book a flight" => "trip",
      "Exercise more" => "fit",
      "Eat healthy" => "food",
      "Be healthy" => "fit",
      "Get clean" => "other"
    }.each do |goal, group|
      assert_equal group, NewStart::WinIdeas.group_for(goal), goal
    end
  end

  test "other goals get the default ideas" do
    assert_equal "other", NewStart::WinIdeas.group_for("Get clean")
    assert_equal "other", NewStart::WinIdeas.group_for("Open a brunch place")
    assert_equal "other", NewStart::WinIdeas.group_for("Gonna have 10k followers")
    assert_equal ideas("other"), NewStart::WinIdeas.for("Get clean")
  end

  test "our own ideas are known across every group" do
    assert NewStart::WinIdeas.our_idea?("Put your shoes by the door")
    assert NewStart::WinIdeas.our_idea?("Send a kind message")
    assert NewStart::WinIdeas.our_idea?("Learn one new word")
    assert NewStart::WinIdeas.our_idea?("Write down the price")
    assert NewStart::WinIdeas.our_idea?("Find a photo of it")
    assert NewStart::WinIdeas.our_idea?("See how much you have now")
    assert NewStart::WinIdeas.our_idea?("Write down one thing you bought")
    assert NewStart::WinIdeas.our_idea?("Write why you want it")
    assert NewStart::WinIdeas.our_idea?("Pick a time for tomorrow")
    assert NewStart::WinIdeas.our_idea?("Tell one friend")
    assert NewStart::WinIdeas.our_idea?("Pick one song to learn")
    assert NewStart::WinIdeas.our_idea?("Read one page")
    assert_not NewStart::WinIdeas.our_idea?("Walk the dog")
    assert_not NewStart::WinIdeas.our_idea?("")
  end

  private

  def ideas(group)
    NewStart::WinIdeas.ideas_for(group)
  end
end
