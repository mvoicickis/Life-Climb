# frozen_string_literal: true

class NewStart
  # Wins the guest's first battle once. A second call is quiet.
  class WinFirstBattle
    class Error < StandardError; end

    def self.call(user:)
      new(user:).call
    end

    def initialize(user:)
      @user = user
    end

    def call
      @user.with_lock do
        @user.reload
        battle = NewStart.first_battle(@user)
        raise Error, "battle missing" if battle.blank?

        battle.reload
        return battle if battle.completed?

        Battles::WinFromMountain.call(battle: battle, user: @user, session: {})
        battle.reload
      end
    end
  end
end
