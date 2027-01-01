# frozen_string_literal: true

class NewStart
  # 1.4 is only for a goal with no digit that is not a starter idea
  # and not "Learn" or "Speak" plus one language name.
  class GoalClear
    def self.needed?(words)
      text = words.to_s.strip
      if text.blank?
        false
      elsif text.match?(/\d/)
        false
      elsif starter_idea?(text)
        false
      elsif named_language?(text)
        false
      else
        true
      end
    end

    def self.starter_idea?(words)
      text = words.to_s.strip
      starter_ideas.any? { |idea| idea.casecmp?(text) }
    end

    def self.named_language?(words)
      parts = words.to_s.strip.split(/\s+/)
      return false unless parts.size == 2

      verb, name = parts
      language_verbs.any? { |item| item.casecmp?(verb) } &&
        NewStart.language_names.any? { |item| item.casecmp?(name) }
    end

    def self.starter_ideas
      Array(I18n.t("start.goal_starters"))
    end

    def self.language_verbs
      Array(I18n.t("start.language_verbs"))
    end
  end
end
