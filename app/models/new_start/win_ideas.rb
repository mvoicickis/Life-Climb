# frozen_string_literal: true

class NewStart
  # First-win ideas that fit the goal. Whole words only; case does not matter.
  # A number may touch the word ("10kg"). "10k" alone is no sport: it can be followers.
  # Love is checked first, so "Save my marriage" is not a money goal.
  class WinIdeas
    GROUPS = %w[love sport language trip money books music].freeze

    def self.for(goal)
      ideas_for(group_for(goal))
    end

    def self.group_for(goal)
      GROUPS.find { |group| matches?(goal, group) } || "other"
    end

    def self.ideas_for(group)
      Array(I18n.t("start.win_ideas.#{group}.ideas")).map { |idea| idea.with_indifferent_access }
    end

    def self.our_idea?(words)
      text = words.to_s.strip
      return false if text.blank?

      (GROUPS + [ "other" ]).any? do |group|
        ideas_for(group).any? { |idea| idea[:words].to_s.casecmp?(text) }
      end
    end

    def self.matches?(goal, group)
      keys_for(group).any? { |word| whole_word?(goal, word) }
    end

    def self.keys_for(group)
      keys = Array(I18n.t("start.win_ideas.#{group}.keys"))
      keys += NewStart.language_names if group == "language"
      keys
    end

    def self.whole_word?(text, word)
      needle = word.to_s
      return false if needle.blank?

      text.to_s.match?(/(?<![[:alpha:]])#{Regexp.escape(needle)}(?![[:alnum:]])/i)
    end
  end
end
