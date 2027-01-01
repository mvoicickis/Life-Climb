# frozen_string_literal: true

class NewStart
  # 1.4 is only for a goal with no digit that is not a starter idea,
  # not "Learn" or "Speak" plus one language name, and not Learn / Play /
  # Learn to play plus one instrument.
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
      elsif named_instrument?(text)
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

    def self.named_instrument?(words)
      text = words.to_s.strip
      rest = if text.match?(/\Alearn to play\s+/i)
        text.sub(/\Alearn to play\s+/i, "")
      elsif text.match?(/\A(?:learn|play)\s+/i)
        text.sub(/\A(?:learn|play)\s+/i, "")
      end
      return false if rest.blank?

      rest = rest.sub(/\Athe\s+/i, "")
      instrument_names.any? { |item| item.casecmp?(rest) }
    end

    def self.starter_ideas
      Array(I18n.t("start.goal_starters"))
    end

    def self.language_verbs
      Array(I18n.t("start.language_verbs"))
    end

    def self.instrument_names
      Array(I18n.t("start.instrument_names"))
    end
  end
end
