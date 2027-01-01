# frozen_string_literal: true

class NewStart
  # One matcher for 1.4 and 1.6. Same keys. On 1.4 money is checked before trip.
  class GoalList
    ORDER = %w[find_love love write debt earn business job trip money language food calm music study books home do_it fit].freeze
    CLEAR_ORDER = %w[find_love love write debt earn business job money trip language food calm music study books home do_it fit].freeze

    def self.for_clear(goal)
      match(goal, CLEAR_ORDER)
    end

    def self.for_win(goal)
      match(goal, ORDER) || "other"
    end

    def self.keys_for(group)
      keys = list_for(group, "keys")
      keys += NewStart.language_names if group == "language"
      keys
    end

    def self.goals_for(group)
      list_for(group, "goals").map { |idea| idea.with_indifferent_access }
    end

    def self.wins_for(group)
      list_for(group, "wins").map { |idea| idea.with_indifferent_access }
    end

    def self.question_for(group)
      key = "start.goal_lists.#{group}.question"
      I18n.t(key) if I18n.exists?(key)
    end

    def self.list_for(group, field)
      key = "start.goal_lists.#{group}.#{field}"
      I18n.exists?(key) ? Array(I18n.t(key)) : []
    end

    def self.match(goal, order)
      found = order.find { |group| matches?(goal, group) }
      return found if found
      return "find_love" if last_find_love?(goal)

      nil
    end

    def self.matches?(goal, group)
      keys_for(group).any? { |word| NewStart::WinIdeas.whole_word?(goal, word) }
    end

    def self.last_find_love?(goal)
      Array(I18n.t("start.find_love_last_keys")).any? { |word| NewStart::WinIdeas.whole_word?(goal, word) }
    end
  end
end
