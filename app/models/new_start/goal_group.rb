# frozen_string_literal: true

class NewStart
  # 1.4 question and ideas. Whole words only; case does not matter.
  # Love is checked before money, so "Save my marriage" stays a love goal.
  class GoalGroup
    GROUPS = %w[love debt money language fit].freeze
    AMOUNT_GROUPS = %w[debt money].freeze

    def self.for(goal)
      GROUPS.find { |group| matches?(goal, group) }
    end

    def self.question_for(goal)
      group = self.for(goal)
      if group
        I18n.t("start.goal_groups.#{group}.question")
      else
        I18n.t("start.clear_title")
      end
    end

    def self.ideas_for(goal)
      group = self.for(goal)
      return [] unless group

      Array(I18n.t("start.goal_groups.#{group}.ideas")).map { |idea| idea.with_indifferent_access }
    end

    def self.whole_goal(original, answer)
      text = answer.to_s.strip
      group = self.for(original)
      finished = if AMOUNT_GROUPS.include?(group) && amount_answer?(text)
        "#{I18n.t("start.clear_#{group}_lead")} #{text}"
      elsif group == "language" && one_word?(text)
        "#{I18n.t("start.clear_language_lead")} #{big_first(text)}"
      else
        text
      end

      NewStart.clip_words(finished)
    end

    def self.matches?(goal, group)
      Array(I18n.t("start.goal_groups.#{group}.keys")).any? { |word| NewStart::WinIdeas.whole_word?(goal, word) }
    end

    def self.amount_answer?(text)
      text.match?(/\A(?:\d|\p{Sc})/)
    end

    def self.one_word?(text)
      text.present? && text.split(/\s+/).one?
    end

    def self.big_first(text)
      text[0].to_s.upcase + text[1..].to_s.downcase
    end
  end
end
