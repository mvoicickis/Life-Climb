# frozen_string_literal: true

# Shared assertions for Today V2 battlefield UI (when @show_plan_route is false).
module TodayV2TestHelper
  def assert_today_v2_all_clear_shell!
    if integration_test?
      assert_select ".lp-dash.is-today-v2", count: 1
      assert_select "#today-battlefield-add-host .lp-today-add-battle", count: 1
      assert_select "#today-end-of-day", count: 0
    else
      assert_selector ".lp-dash.is-today-v2", count: 1
      assert_selector "#today-battlefield-add-host .lp-today-add-battle",
                      visible: :all,
                      wait: 5
      assert_no_selector "#today-end-of-day", visible: :all
    end
  end

  def assert_today_v2_shell!
    if integration_test?
      assert_select ".lp-dash.is-today-v2", count: 1
      assert_select ".lp-today-v2-header", count: 1
      assert_select ".lp-today-v2-field", count: 1
      assert_select "#today-dash-nav .lp-dash-nav.is-v4", count: 1
    else
      assert_selector ".lp-dash.is-today-v2", count: 1, wait: 8
      assert_selector ".lp-today-v2-header", count: 1, wait: 8
      assert_selector ".lp-today-v2-field", count: 1, wait: 8
      assert_selector "#today-dash-nav .lp-dash-nav.is-v4", count: 1, wait: 8
    end
  end

  def assert_no_legacy_today_shell!
    if integration_test?
      assert_select ".lp-dash-hero", count: 0
      assert_select ".lp-dash-timeline", count: 0
      assert_select ".lp-dash-daystrip", count: 0
      assert_select ".lp-dash-done-fold", count: 0
    else
      assert_no_selector ".lp-dash-hero"
      assert_no_selector ".lp-dash-timeline"
      assert_no_selector ".lp-dash-daystrip"
      assert_no_selector ".lp-dash-done-fold"
    end
  end

  def assert_battle_row!(title:, camp: nil, todo: nil)
    if integration_test?
      assert_select "#today-battlefield-rows .lp-today-v2-row__title", text: title
      # PR1 Look: camp labels removed from battle rows (camp: kept for call-site compat).
      assert_select "#today-battlefield-rows .lp-today-v2-row__camp", count: 0
      assert_select "#today-battlefield-rows .lp-today-v2-row__camp-inline", count: 0
      assert_select "#today-battlefield-rows .lp-today-v2-row[data-todo-id=?]", todo.id.to_s if todo
    else
      assert_selector "#today-battlefield-rows .lp-today-v2-row__title", text: title
      assert_no_selector "#today-battlefield-rows .lp-today-v2-row__camp-inline"
      assert_selector "#today-battlefield-rows .lp-today-v2-row[data-todo-id='#{todo.id}']" if todo
    end
  end

  def assert_battle_row_absent!(title:)
    if integration_test?
      assert_select "#today-battlefield-rows .lp-today-v2-row__title", text: title, count: 0
    else
      assert_no_selector "#today-battlefield-rows .lp-today-v2-row__title", text: title
    end
  end

  def assert_won_battle_row!(title:, todo: nil, wait: 5)
    if integration_test?
      assert_select "#today-battlefield-won-list .lp-today-v2-row__title", text: title
      assert_select "#today-battlefield-won-list .lp-today-v2-row[data-todo-id=?]", todo.id.to_s if todo
    else
      assert_selector "#today-battlefield-won-list .lp-today-v2-row__title",
                      text: title,
                      visible: :all,
                      wait: wait
      if todo
        assert_selector "#today-battlefield-won-list .lp-today-v2-row[data-todo-id='#{todo.id}']",
                        visible: :all,
                        wait: wait
      end
    end
  end

  def dismiss_onboarding_missions!(user)
    user.missions.for_day(Date.current).primary.incomplete.find_each do |mission|
      Missions::Complete.call(user: user, mission: mission)
    end
  end

  # System tests — complete a practice objective when Today V2 has no quest sheet UI.
  def patch_practice_task!(task, completed: "1", amount: nil)
    params = { completed: completed }
    params[:amount] = amount if amount
    page.execute_script(<<~JS, practice_task_path(task), params)
      (async () => {
        const url = arguments[0];
        const params = arguments[1];
        const csrf = document.querySelector("meta[name='csrf-token']")?.content;
        await fetch(url, {
          method: "PATCH",
          headers: {
            "X-CSRF-Token": csrf,
            "Content-Type": "application/x-www-form-urlencoded",
            "Accept": "text/vnd.turbo-stream.html, text/html"
          },
          body: new URLSearchParams(params).toString(),
          credentials: "same-origin"
        });
      })();
    JS
    sleep 0.4
  end

  # Habits card is collapsed by default on Today V2.
  def expand_today_habits!
    toggle = find(".lp-dash-anytime__toggle", wait: 5)
    return if toggle["aria-expanded"] == "true"

    toggle.click
    assert_selector ".lp-dash-anytime.is-open .lp-dash-anytime__body:not([hidden])", wait: 5
  end

  def click_battle_row_check!(todo: nil, label: nil)
    dismiss_first_tip_overlay! if respond_to?(:dismiss_first_tip_overlay!)

    selector =
      if todo
        ".lp-today-v2-row[data-todo-id='#{todo.id}'] .lp-today-v2-row__check"
      else
        "button.lp-today-v2-row__check[aria-label*='#{label}']"
      end
    find(selector).click
  end

  private

  def integration_test?
    !respond_to?(:assert_selector)
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include TodayV2TestHelper
end
