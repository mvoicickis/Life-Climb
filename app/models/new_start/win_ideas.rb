# frozen_string_literal: true

class NewStart
  # First-win ideas that fit the goal. Whole words only; case does not matter.
  # A number may touch the word ("10kg"). "10k" alone is no sport: it can be followers.
  # Trip is checked before money, so "Save money to buy a car" gets the buying wins.
  class WinIdeas
    def self.for(goal)
      ideas_for(group_for(goal))
    end

    def self.group_for(goal)
      NewStart::GoalList.for_win(goal)
    end

    def self.ideas_for(group)
      NewStart::GoalList.wins_for(group)
    end

    def self.our_idea?(words)
      text = words.to_s.strip
      return false if text.blank?

      (NewStart::GoalList::ORDER + [ "other" ]).any? do |group|
        ideas_for(group).any? { |idea| idea[:words].to_s.casecmp?(text) }
      end
    end

    def self.whole_word?(text, word)
      needle = word.to_s
      return false if needle.blank?

      text.to_s.match?(/(?<![[:alpha:]])#{Regexp.escape(needle)}(?![[:alnum:]])/i)
    end
  end
end
