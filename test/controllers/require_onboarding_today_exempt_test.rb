# frozen_string_literal: true

require "test_helper"

class RequireOnboardingTodayExemptTest < ActiveSupport::TestCase
  class GateProbe < ApplicationController
    class << self
      attr_accessor :probe_controller_name
    end

    def controller_name
      self.class.probe_controller_name || super
    end
  end

  test "hierarchy gate exempt includes every dashboard and today route controller" do
    names = today_route_controller_names
    assert names.many?, "expected Today/dashboard controllers from routes"

    probe = GateProbe.new
    names.each do |name|
      GateProbe.probe_controller_name = name
      assert probe.send(:hierarchy_gate_exempt?),
             "#{name} must be in hierarchy_gate_exempt? (routes: dashboard/* and today/*)"
    end
  ensure
    GateProbe.probe_controller_name = nil
  end

  private

  def today_route_controller_names
    Rails.application.routes.routes.filter_map do |route|
      ctrl = route.defaults[:controller]
      next if ctrl.blank?
      next unless ctrl == "dashboard" || ctrl.start_with?("dashboard/", "today/")

      ctrl.split("/").last
    end.uniq.sort
  end
end
