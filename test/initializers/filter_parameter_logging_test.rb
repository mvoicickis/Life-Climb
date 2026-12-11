# frozen_string_literal: true

require "test_helper"

class FilterParameterLoggingTest < ActiveSupport::TestCase
  test "filters two-factor codes, push subscription secrets, and not author" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    code_only = filter.filter({ "code" => "858857" })
    assert_equal "[FILTERED]", code_only["code"]

    subscription = filter.filter(
      "subscription" => {
        "auth" => "x",
        "p256dh" => "y",
        "endpoint" => "https://e"
      }
    )
    sub = subscription["subscription"]
    assert_equal "[FILTERED]", sub["auth"]
    assert_equal "[FILTERED]", sub["p256dh"]
    assert_equal "https://e", sub["endpoint"]

    author = filter.filter({ "author" => "Mareks" })
    assert_equal "Mareks", author["author"]
  end
end
