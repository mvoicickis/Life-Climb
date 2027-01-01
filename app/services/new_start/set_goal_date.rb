# frozen_string_literal: true

class NewStart
  # Writes the guest's chosen finish day on their start goal, once, all or nothing.
  class SetGoalDate
    class Error < StandardError; end
    class Invalid < StandardError; end

    CHOICES = %w[three_months day year none].freeze
    FAR_YEARS = 10

    def self.call(user:, choice:, day: nil)
      new(user:, choice:, day:).call
    end

    def initialize(user:, choice:, day: nil)
      @user = user
      @choice = choice.to_s
      @day = day
    end

    def call
      due = due_on_for_choice
      raise Invalid if due.blank?

      @user.with_lock do
        @user.reload
        goal = NewStart.start_goal(@user)
        raise Error, "goal missing" if goal.blank?

        goal.update!(due_on: due)
        @user.update!(start_draft: NewStart.draft_for(@user).merge("date_choice" => @choice))
      end
    end

    private

    def due_on_for_choice
      raise Invalid unless CHOICES.include?(@choice)

      today = Date.current
      case @choice
      when "three_months" then today.advance(months: 3)
      when "year", "none" then today.advance(years: 1)
      when "day" then parsed_day(today)
      end
    end

    def parsed_day(today)
      date = Date.iso8601(@day.to_s)
      return if date <= today
      return if date > today.advance(years: FAR_YEARS)

      date
    rescue ArgumentError, Date::Error
      nil
    end
  end
end
