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

  test "filters start goal words" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    filtered = filter.filter("goal" => "Get fit", "start_draft" => { "goal" => "Get fit" }, "time_zone" => "Europe/Berlin")
    assert_equal "[FILTERED]", filtered["goal"]
    assert_equal "[FILTERED]", filtered["start_draft"]
    assert_equal "Europe/Berlin", filtered["time_zone"]
  end

  test "filters the win field and not other words that contain win" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    filtered = filter.filter("win" => "Do 10 squats", "window" => "goal-window", "winning" => "keep")
    assert_equal "[FILTERED]", filtered["win"]
    assert_equal "goal-window", filtered["window"]
    assert_equal "keep", filtered["winning"]
  end
end
