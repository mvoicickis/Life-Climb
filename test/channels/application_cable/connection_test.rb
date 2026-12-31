# frozen_string_literal: true

require "test_helper"

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    tests ApplicationCable::Connection

    test "refuses an expired session" do
      user = users(:one)
      session_record = user.sessions.create!
      session_record.update_columns(created_at: 366.days.ago, updated_at: 366.days.ago)

      cookies.signed[:session_id] = session_record.id

      assert_reject_connection { connect }
    end
  end
end
