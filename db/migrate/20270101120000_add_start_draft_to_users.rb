# frozen_string_literal: true

# Guest start words live on the user, so a lost session never drops the goal.
class AddStartDraftToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :start_draft, :json, default: {}, null: false
  end
end
