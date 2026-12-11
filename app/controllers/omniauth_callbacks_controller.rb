# frozen_string_literal: true

class OmniauthCallbacksController < ApplicationController
  allow_unauthenticated_access only: %i[ google_oauth2 failure google_native_start google_native ]

  def google_oauth2
    auth = request.env["omniauth.auth"]
    return google_sign_in_failed! if auth.blank?

    result = Auth::GoogleSignIn.call(auth, referrer: Referrals.referrer_for(cookies))
    return google_sign_in_failed! unless result.ok?

    complete_sign_in!(result.user, new_account: result.new_account)
  end

  def failure
    google_sign_in_failed!
  end

  def google_native_start
    redirect_to new_session_path
  end

  def google_native
    claims = Auth::GoogleIdToken.verify(params[:id_token])
    return google_sign_in_failed! if claims.blank?

    status = Auth::GoogleNativeNonce.consume(session, claims["nonce"])
    if status == :missing
      Rails.logger.warn("[Auth::GoogleNativeNonce] MissingClaim")
    elsif status != :ok
      return google_sign_in_failed!
    end

    result = Auth::GoogleSignIn.call(
      { "extra" => { "raw_info" => claims } },
      referrer: Referrals.referrer_for(cookies)
    )
    return google_sign_in_failed! unless result.ok?

    complete_sign_in!(result.user, new_account: result.new_account)
  end

  private

  def google_sign_in_failed!
    redirect_to new_session_path, alert: t("auth.google_sign_in_failed")
  end
end
