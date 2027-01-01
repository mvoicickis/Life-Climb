Rails.application.routes.draw do
  resource :session
  get "/auth/google_oauth2/callback", to: "omniauth_callbacks#google_oauth2"
  get "/auth/failure", to: "omniauth_callbacks#failure"
  get "/auth/google_native/start", to: "omniauth_callbacks#google_native_start"
  post "/auth/google_native", to: "omniauth_callbacks#google_native"
  resources :passwords, param: :token
  resource :registration, only: %i[ new create ]
  resource :two_factor_session, only: %i[ new create destroy ]

  root "pages#home"
  get "start", to: "starts#show", as: :start
  get "start/animal", to: "starts#animal", as: :start_animal
  post "start/animal", to: "starts#pick_animal"
  get "start/goal", to: "starts#goal", as: :start_goal
  post "start/goal", to: "starts#save_goal"
  get "start/clear", to: "starts#clear", as: :start_clear
  post "start/clear", to: "starts#save_clear"
  get "start/win", to: "starts#win", as: :start_win
  post "start/win", to: "starts#save_win"
  get "start/now", to: "starts#now", as: :start_now
  post "start/now", to: "starts#save_now"
  get "start/later", to: "starts#later", as: :start_later
  post "start/later", to: "starts#save_later"
  get "start/won", to: "starts#won", as: :start_won
  get "start/day", to: "starts#day", as: :start_day
  get "start/date", to: "starts#date", as: :start_date
  post "start/date", to: "starts#save_date"
  get "start/save", to: "starts#save", as: :start_save
  post "start/save/later", to: "starts#save_climb_later", as: :start_save_later
  get "start/save/email", to: "starts#save_email", as: :start_save_email
  post "start/save/email", to: "starts#create_save_email"
  get "start/reminders", to: "starts#reminders", as: :start_reminders
  get "blog", to: "blog#index", as: :blog
  get "blog/:slug", to: "blog#show", as: :blog_post
  get "sitemap.xml", to: "sitemaps#show", defaults: { format: :xml }
  get "privacy", to: "legal#privacy", as: :privacy
  get "terms", to: "legal#terms", as: :terms
  get "delete-account", to: "legal#delete_account", as: :delete_account
  get "impressum", to: "legal#impressum", as: :impressum
  get "/.well-known/assetlinks.json", to: "play/asset_links#show", as: :play_asset_links
  get "/climb/:token", to: "climb_together/invites#show", as: :climb_invite
  post "/climb/:token/accept", to: "climb_together/invites#accept", as: :accept_climb_invite
  get "/climb_together", to: "climb_together/pages#show", as: :climb_together
  post "/climb_together/high_five", to: "climb_together/high_fives#create", as: :climb_together_high_five
  post "/climb_together/high_five_back", to: "climb_together/high_fives#cheer_back", as: :climb_together_high_five_back
  resource :dashboard, only: :show, controller: "dashboard" do
    resource :quick_battles, only: :create, controller: "dashboard/quick_battles"
  end
  get "no-internet", to: "no_internet#show", as: :no_internet
  post "/today/battles", to: "dashboard/today_battles#create", as: :today_battles
  post "/today/cheer_seen", to: "today/cheer_seens#create", as: :today_cheer_seen
  patch "/today/focus", to: "today/focuses#update", as: :today_focus
  resource :today_commitment, only: [], controller: "today_commitments" do
    patch :level_up
    patch :decline
  end
  resource :today_end_day, only: %i[create destroy], controller: "today_end_days"
  resource :today_eod_acknowledge, only: :create, controller: "today/eod_acknowledges"
  resource :today_plan_tomorrow_battle, only: :create, controller: "today/plan_tomorrow_battles"
  resource :day_shield_tip, only: :destroy
  resource :first_tip_ack, only: :create, controller: "first_tip_acks"
  resource :install_offer, only: %i[ destroy update ]
  resource :push_offer, only: %i[ destroy update ] do
    patch :shown, on: :member
    patch :accept, on: :member
  end
  resource :streak_commitment, only: %i[ create destroy ], controller: "streak_commitments" do
    post :decline, on: :member
  end
  resource :life_map, only: :show, controller: "life_maps"
  resource :missions, only: :show, controller: "missions"
  resource :account, only: :destroy
  resource :settings, only: %i[ show update ] do
    get "name/edit", to: "settings#edit_name", as: :edit_name, on: :collection
    get "today_count/edit", to: "settings#edit_today_count", as: :edit_today_count, on: :collection
    patch :commitment, action: :update_commitment
  end
  resource :push_config, only: :show, controller: "push_configs"
  resource :push_subscription, only: %i[ create destroy ], controller: "push_subscriptions" do
    post :test
  end
  resource :native_push_token, only: %i[ create destroy ], controller: "native_push_tokens"
  get "/native/notifications/enable", to: "native/notifications#enable", as: :native_notifications_enable
  resource :notification_time_zone, only: :update, controller: "notification_time_zones"
  namespace :notifications do
    resource :quick_add, only: :create, controller: "quick_adds"
    resource :mark_done, only: :create, controller: "mark_dones"
    resource :snooze, only: :create, controller: "snoozes"
    resource :morning_nudge, only: :create, controller: "morning_nudges"
    resource :evening_nudge, only: :create, controller: "evening_nudges"
  end
  namespace :settings do
    resource :avatar, only: :update, controller: "avatars"
    resource :notifications, only: %i[ show update ], controller: "notifications"
    resource :two_factor, only: %i[ show create destroy ], controller: "two_factors" do
      post :confirm
      post :regenerate_backup_codes
    end
  end
  patch "settings/reorder", to: "settings#reorder", as: :reorder_settings
  patch "settings/habits/:id", to: "settings#update_habit", as: :settings_habit
  resource :life_area_selections, only: %i[ show update ], controller: "life_area_selections"
  resource :v2_onboarding, only: %i[ show update ], controller: "v2_onboardings"
  resource :summit_next_goal, only: %i[ show update ], controller: "summit_next_goals"
  resources :life_journeys, only: %i[ new create show update ] do
    resource :completion, only: :create, controller: "journey_completions"
    resources :journey_targets, only: %i[ create ]
    resource :first_camp_reveal, only: :update
    resources :first_camp_battles, only: :create
    resource :camp_arrangement, only: :update do
      post :open
      post :reopen
    end
  end
  resources :strategy_goals, only: %i[ create update destroy ] do
    member do
      get :objectives
    end
    resources :practice_tasks, only: %i[ create ]
    resources :habit_links, only: :create, controller: "strategy_goal_habit_links"
    resource :manual_completion, only: %i[ create destroy ], controller: "strategy_goal_completions"
    resource :camp_day, only: %i[ create update ], controller: "strategy_goal_camp_days"
  end
  resources :practice_tasks, only: %i[ update destroy ]
  resources :first_climbs, only: :create
  post "life_journey_plant_destinations", to: "life_journey_plant_destinations#create", as: :life_journey_plant_destinations
  resources :strategy_quantity_logs, only: :create
  resources :strategy_goal_restores, only: :create
  resource :mountain_trail_tour, only: :update, controller: "mountain_trail_tours"
  resource :base_camp_intro, only: :update, controller: "base_camp_intros"
  post "battle_reopens/:id", to: "battle_reopens#create", as: :battle_reopen
  resources :journey_targets, only: %i[ destroy ] do
    member do
      post :log
    end
  end
  resource :next_mountain, only: %i[ show update ], controller: "next_mountains"
  resource :companion_guide, only: %i[ show create ], controller: "companion_guides"
  resource :companion_pick, only: :update
  resource :weekly_planner, only: %i[ show create ], controller: "weekly_planners"
  resource :focus, only: %i[ show update ], controller: "focus"
  resource :world, only: :show, controller: "worlds" do
    patch :focus
  end
  resource :today_mission, only: :create, controller: "today_missions"
  resources :daily_todos, only: %i[ create update destroy ] do
    member do
      post :complete
      delete :complete, action: :uncomplete
      post :create_step
    end
  end
  resource :battle_completion, only: :create, controller: "battle_completions"
  post "battle_wins/:id", to: "battle_wins#create", as: :battle_win
  post "missions/:mission_id/complete", to: "mission_completions#create", as: :mission_completion

  resource :onboarding, only: %i[ show update ], controller: "onboarding"
  resources :life_areas, only: %i[ show update ] do
    member do
      post :focus
      post :closer
    end
  end
  resource :building, only: :show, controller: "buildings"
  resources :buildings, only: [] do
    member do
      post :focus
      post :ship
    end
  end
  resources :today_actions, only: :create do
    member do
      post :complete
    end
  end
  resources :finished_products, only: %i[ index show ]
  resource :life_points, only: :show, controller: "life_points" do
    get :more
  end
  resources :dreams, only: :update
  resources :goals, only: :create
  resource :support, only: :show, controller: "supports"
  post "support/dismiss", to: "supports#dismiss_moment", as: :dismiss_support_moment
  resource :about, only: :show, controller: "abouts"
  resource :pricing, only: :show, controller: "pricing"

  namespace :billing do
    post "checkout", to: "checkouts#create"
    post "portal", to: "portals#create"
    post "webhook", to: "webhooks#create"
  end

  resources :areas, only: %i[ index create update destroy ] do
    member do
      patch :move
    end
  end
  resources :habits do
    resources :improvement_projects, only: :create, controller: "habit_improvement_projects"
    member do
      patch :raise_goal
      patch :decline_goal_raise
    end
  end
  resources :feedbacks, only: %i[ new create ]
  resource :strategy_help, only: :create, controller: "strategy_helps"
  resources :completions, only: %i[create destroy]
  resources :daily_logs, only: :create

  resource :locale, only: :update, controller: "locales"

  namespace :developer do
    resource :tools, only: [], controller: "tools" do
      post :restart_new_player_experience
    end
  end

  namespace :admin do
    root to: "dashboard#show"
    resource :statistics, only: :show, controller: "statistics"
    resource :system, only: :show, controller: "systems"
    resource :ops, only: %i[ show update ], controller: "ops"
    resource :strategy, only: %i[ show create ], controller: "strategy"
    resources :dev_board_items, only: %i[index create update destroy], path: "dev_board" do
      member do
        patch :move
      end
    end
    resources :feedbacks, only: %i[ index destroy ]
    resources :testers, only: :index
    resources :beta_signups, only: %i[index destroy]
    resources :referrals, only: :index
    resources :beta_testers, only: %i[index create]
    patch "beta_testers/invites/:user_id", to: "beta_testers#invite", as: :beta_tester_invite
    patch "beta_testers/invites/:user_id/undo", to: "beta_testers#uninvite", as: :beta_tester_uninvite
    resources :tester_contacts, only: %i[ edit update ], param: :user_id
    resources :users, only: %i[ index show edit update destroy ] do
      member do
        patch :promote
        patch :demote
      end
    end
    resources :impersonations, only: %i[ create destroy ]
    resources :blog_posts do
      member do
        get :preview
        patch :publish
        patch :unpublish
        delete :remove_cover
      end
    end
  end

  get "up" => "rails/health#show", as: :rails_health_check

  # Dynamic PWA files from app/views/pwa/* (also linked in application layout)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest, defaults: { format: :json }
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker, defaults: { format: :js }
end
