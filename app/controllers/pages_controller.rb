class PagesController < ApplicationController
  GOOGLE_PLAY_URL = "https://play.google.com/store/apps/details?id=app.lifeclimb"
  allow_unauthenticated_access only: :home
  layout "landing"

  def home
    if authenticated?
      redirect_to(current_user.needs_onboarding? ? onboarding_entry_path : dashboard_path)
      return
    end

    if shared_link_on_android_without_app?
      redirect_to GOOGLE_PLAY_URL, allow_other_host: true
      return
    end

    Analytics::Track.call(name: "landing_viewed")
  end

  private

  # A phone that has the app opens it before the website loads, so here the app is missing.
  # Only shared links (?s=lp). iPhones, computers and link previews keep the normal page.
  def shared_link_on_android_without_app?
    return false unless params[:s] == "lp"
    return false if play_app? || helpers.hotwire_native_android?

    agent = request.user_agent.to_s
    agent.include?("Android") && !agent.match?(/bot|crawl|spider|facebookexternalhit/i)
  end
end
