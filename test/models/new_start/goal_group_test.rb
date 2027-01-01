# frozen_string_literal: true

require "test_helper"

class NewStart::GoalGroupTest < ActiveSupport::TestCase
  test "love goals ask what they will do together" do
    %w[relationship marriage wife husband].each do |word|
      assert_equal "love", NewStart::GoalGroup.for("My #{word}"), word
    end
    assert_equal "love", NewStart::GoalGroup.for("More time with family")
    assert_equal "love", NewStart::GoalGroup.for("Save my marriage")
    assert_equal "What will you do together?", NewStart::GoalGroup.question_for("Save my marriage")
    assert_equal idea_words("love"), NewStart::GoalGroup.ideas_for("Save my marriage").map { |idea| idea[:words] }
    assert_equal [ "💛", "📞", "👋" ], NewStart::GoalGroup.ideas_for("Save my marriage").map { |idea| idea[:emoji] }
  end

  test "find love goals ask how to meet someone" do
    assert_equal "find_love", NewStart::GoalGroup.for("Find love")
    assert_equal "find_love", NewStart::GoalGroup.for("Find a husband")
    assert_equal "What will you do to meet someone?", NewStart::GoalGroup.question_for("Find a husband")
    assert_equal idea_words("find_love"), NewStart::GoalGroup.ideas_for("Find love").map { |idea| idea[:words] }
  end

  test "lone love words are checked last" do
    assert_equal "find_love", NewStart::GoalGroup.for("Love")
    assert_equal "find_love", NewStart::GoalGroup.for("Girlfriend")
    assert_equal "job", NewStart::GoalGroup.for("Get a job I love")
    assert_equal "love", NewStart::GoalGroup.for("Wife")
  end

  test "debt goals ask how much to pay off" do
    [ "debt", "debts", "debt-free", "loan", "loans" ].each do |word|
      assert_equal "debt", NewStart::GoalGroup.for("My #{word}"), word
    end
    assert_equal "debt", NewStart::GoalGroup.for("Pay off my car")
    assert_equal "How much do you want to pay off?", NewStart::GoalGroup.question_for("Get out of debt")
    assert_equal idea_words("debt"), NewStart::GoalGroup.ideas_for("Get out of debt").map { |idea| idea[:words] }
  end

  test "money goals ask how much" do
    %w[save saving savings].each do |word|
      assert_equal "money", NewStart::GoalGroup.for("I want to #{word}"), word
    end
    assert_equal "How much?", NewStart::GoalGroup.question_for("Save money")
    assert_equal idea_words("money"), NewStart::GoalGroup.ideas_for("Save money").map { |idea| idea[:words] }
  end

  test "save money to buy a car still asks how much" do
    assert_equal "money", NewStart::GoalGroup.for("Save money to buy a car")
    assert_equal "How much?", NewStart::GoalGroup.question_for("Save money to buy a car")
  end

  test "a goal to earn money asks how much more each month" do
    assert_equal "earn", NewStart::GoalGroup.for("Make more money")
    assert_equal "How much more each month?", NewStart::GoalGroup.question_for("Make more money")
    assert_equal idea_words("earn"), NewStart::GoalGroup.ideas_for("Make more money").map { |idea| idea[:words] }
    assert_equal "Earn 3000 more a month", NewStart::GoalGroup.whole_goal("Make more money", "3000")
  end

  test "language goals ask which one" do
    assert_equal "language", NewStart::GoalGroup.for("Learn a language")
    assert_equal "language", NewStart::GoalGroup.for("Speak languages")
    assert_equal "Which one?", NewStart::GoalGroup.question_for("Learn a language")
    assert_equal idea_words("language"), NewStart::GoalGroup.ideas_for("Learn a language").map { |idea| idea[:words] }
  end

  test "fit goals ask what they want most" do
    %w[fit shape healthy weight muscle muscles].each do |word|
      assert_equal "fit", NewStart::GoalGroup.for("Get #{word}"), word
    end
    assert_equal "What do you want most?", NewStart::GoalGroup.question_for("Get fit")
    assert_equal idea_words("fit"), NewStart::GoalGroup.ideas_for("Get fit").map { |idea| idea[:words] }
  end

  test "trip and other goals keep today's question and no ideas" do
    assert_nil NewStart::GoalGroup.for("Book a flight")
    assert_equal "How will you know you made it?", NewStart::GoalGroup.question_for("Book a flight")
    assert_equal [], NewStart::GoalGroup.ideas_for("Book a flight")
    assert_nil NewStart::GoalGroup.for("Get clean")
    assert_equal "How will you know you made it?", NewStart::GoalGroup.question_for("Get clean")
    assert_equal [], NewStart::GoalGroup.ideas_for("Get clean")
  end

  test "groups ignore case and match whole words only" do
    assert_equal "fit", NewStart::GoalGroup.for("GET FIT")
    assert_nil NewStart::GoalGroup.for("fitness")
    assert_equal "love", NewStart::GoalGroup.for("SAVE MY MARRIAGE")
  end

  test "short money and debt answers become a whole goal" do
    assert_equal "Save 800", NewStart::GoalGroup.whole_goal("Save money", "800")
    assert_equal "Save $50", NewStart::GoalGroup.whole_goal("Save money", "$50")
    assert_equal "Pay off 2000", NewStart::GoalGroup.whole_goal("Get out of debt", "2000")
    assert_equal "Pay off €100", NewStart::GoalGroup.whole_goal("Get out of debt", "€100")
  end

  test "a one-word language answer becomes Learn with a big first letter" do
    assert_equal "Learn Italian", NewStart::GoalGroup.whole_goal("Learn a language", "italian")
    assert_equal "Learn Italian", NewStart::GoalGroup.whole_goal("Learn a language", "ITALIAN")
  end

  test "write books and earn numbers become a whole goal" do
    assert_equal "Write a book of 80 pages", NewStart::GoalGroup.whole_goal("Write a book", "80")
    assert_equal "Write a book of 80 pages", NewStart::GoalGroup.whole_goal("Write a book", "80 pages")
    assert_equal "Read 10 books", NewStart::GoalGroup.whole_goal("Read more books", "10")
    assert_equal "Read 10 books", NewStart::GoalGroup.whole_goal("Read more books", "10 books")
    assert_equal "Earn 300 more a month", NewStart::GoalGroup.whole_goal("Earn more", "300")
    assert_equal "Earn 1,000 more a month", NewStart::GoalGroup.whole_goal("Make more money", "1,000")
    assert_equal "Earn 300 € more a month", NewStart::GoalGroup.whole_goal("Make more money", "300 €")
    assert_equal "Earn 300 euros more a month", NewStart::GoalGroup.whole_goal("Make more money", "300 euros")
    assert_equal "Earn $300 more a month", NewStart::GoalGroup.whole_goal("Make more money", "$300")
    assert_equal "300 a month", NewStart::GoalGroup.whole_goal("Make more money", "300 a month")
  end

  test "longer own answers stay as typed" do
    assert_equal "every morning", NewStart::GoalGroup.whole_goal("Save money", "every morning")
    assert_equal "about 800", NewStart::GoalGroup.whole_goal("Save money", "about 800")
    assert_equal "italian please", NewStart::GoalGroup.whole_goal("Learn a language", "italian please")
    assert_equal "800", NewStart::GoalGroup.whole_goal("Get fit", "800")
    assert_equal "Save 1,000", NewStart::GoalGroup.whole_goal("Save money", "Save 1,000")
    assert_equal "80 pages please", NewStart::GoalGroup.whole_goal("Write a book", "80 pages please")
    assert_equal "about 10 books", NewStart::GoalGroup.whole_goal("Read more books", "about 10 books")
  end

  test "a whole goal never goes past 50 letters" do
    long = "8" * 50
    finished = NewStart::GoalGroup.whole_goal("Save money", long)
    assert_operator finished.length, :<=, NewStart::WORDS_MAX
    assert finished.start_with?("Save ")
  end

  test "every 1.4 goal idea finds its own list again on 1.6 and stays within 50 letters" do
    NewStart::GoalList::ORDER.each do |group|
      NewStart::GoalGroup.ideas_for_group(group).each do |idea|
        words = idea[:words].to_s
        assert_operator words.length, :<=, NewStart::WORDS_MAX, words
        assert_equal group, NewStart::WinIdeas.group_for(words), words
      end
    end
  end

  private

  def idea_words(group)
    {
      "find_love" => [ "Go on 12 first dates", "Meet 20 new people", "Join 3 new groups" ],
      "love" => [ "Go on 12 dates", "Call Mom 20 times", "Meet friends 12 times" ],
      "debt" => [ "Pay off 500", "Pay off 1,000", "Pay off 5,000" ],
      "money" => [ "Save 500", "Save 1,000", "Save 5,000" ],
      "earn" => [ "Earn 200 more a month", "Earn 500 more a month", "Earn 1,000 more a month" ],
      "language" => [ "Learn English", "Learn Spanish", "Learn German" ],
      "fit" => [ "Lose 5 kg", "Exercise 100 times", "Run a 10K" ]
    }.fetch(group)
  end
end
