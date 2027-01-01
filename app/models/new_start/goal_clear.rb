# frozen_string_literal: true

class NewStart
  # 1.4 is only for a goal with no digit that is not one of the six starter ideas.
  class GoalClear
    def self.needed?(words)
      text = words.to_s.strip
      if text.blank?
        false
      elsif text.match?(/\d/)
        false
      elsif starter_idea?(text)
        false
      else
        true
      end
    end

    def self.starter_idea?(words)
      text = words.to_s.strip
      starter_ideas.any? { |idea| idea.casecmp?(text) }
    end

    def self.fit_goal?(words)
      "Get fit".casecmp?(words.to_s.strip)
    end

    def self.starter_ideas
      Array(I18n.t("start.goal_starters"))
    end
  end
end
