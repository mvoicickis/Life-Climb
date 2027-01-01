# frozen_string_literal: true

class NewStart
  # 1.4 question and ideas. Whole words only; case does not matter.
  # Money is checked before trip, so "Save money to buy a car" still asks how much.
  class GoalGroup
    AMOUNT_GROUPS = %w[debt money].freeze
    NUMBER_GROUPS = {
      "write" => "pages",
      "books" => "books",
      "earn" => nil
    }.freeze

    def self.for(goal)
      group = NewStart::GoalList.for_clear(goal)
      return if group.blank?
      return if NewStart::GoalList.goals_for(group).empty?

      group
    end

    def self.question_for(goal)
      group = self.for(goal)
      question = group && NewStart::GoalList.question_for(group)
      if question.present?
        question
      else
        I18n.t("start.clear_title")
      end
    end

    def self.ideas_for(goal)
      group = self.for(goal)
      return [] unless group

      ideas_for_group(group)
    end

    def self.ideas_for_group(group)
      NewStart::GoalList.goals_for(group)
    end

    def self.whole_goal(original, answer)
      text = answer.to_s.strip
      group = self.for(original)
      finished = if AMOUNT_GROUPS.include?(group) && amount_answer?(text)
        "#{I18n.t("start.clear_#{group}_lead")} #{text}"
      elsif group == "language" && one_word?(text)
        "#{I18n.t("start.clear_language_lead")} #{big_first(text)}"
      elsif NUMBER_GROUPS.key?(group) && (number = numbered_answer(text, NUMBER_GROUPS[group]))
        I18n.t("start.clear_#{group}_goal", n: number)
      else
        text
      end

      NewStart.clip_words(finished)
    end

    def self.amount_answer?(text)
      text.match?(/\A(?:\d|\p{Sc})/)
    end

    def self.numbered_answer(text, extra_word)
      parts = text.to_s.strip.split(/\s+/)
      if extra_word.present?
        return parts[0] if parts.one? && number?(parts[0])
        return parts[0] if parts.size == 2 && number?(parts[0]) && parts[1].casecmp?(extra_word)
      elsif money_amount?(text)
        return text.to_s.strip
      end

      nil
    end

    # "300", "€300", "300 €" and "300 euros" are all an amount.
    def self.money_amount?(text)
      text.to_s.strip.match?(/\A(?:\p{Sc}\s?)?\d[\d.,]*k?(?:\s?(?:\p{Sc}|euros?|eur|dollars?|usd))?\z/i)
    end

    def self.number?(text)
      text.to_s.match?(/\A(?:\p{Sc})?\d[\d.,]*k?\z|\A\d[\d.,]*k?\p{Sc}\z/i)
    end

    def self.one_word?(text)
      text.present? && text.split(/\s+/).one?
    end

    def self.big_first(text)
      text[0].to_s.upcase + text[1..].to_s.downcase
    end
  end
end
