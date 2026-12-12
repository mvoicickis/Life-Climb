# frozen_string_literal: true

class NativePushTokensController < ApplicationController
  def create
    token_value = params[:token].to_s.strip
    if token_value.blank?
      return render json: { ok: false, errors: [ "Token can't be blank" ] }, status: :unprocessable_entity
    end

    # Token is unique globally — reassign if this device registered under another account.
    record = NativePushToken.find_or_initialize_by(token: token_value)
    record.assign_attributes(user: current_user, last_seen_at: Time.current)

    if record.save
      status = record.previously_new_record? ? :created : :ok
      render json: { ok: true, id: record.id }, status: status
    else
      render json: { ok: false, errors: record.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    removed = current_user.native_push_tokens.where(token: params[:token].to_s).delete_all
    render json: { ok: true, removed: removed }
  end
end
