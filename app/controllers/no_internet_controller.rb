# frozen_string_literal: true

class NoInternetController < ApplicationController
  # Loading this page must not write planning_version or bounce the climber away.
  skip_onboarding_check

  def show
  end
end
