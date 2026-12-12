# frozen_string_literal: true

class CreateNativePushTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :native_push_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.text :token, null: false
      t.string :platform, null: false, default: "android"
      t.datetime :last_seen_at
      t.datetime :last_success_at
      t.datetime :last_error_at
      t.string :last_error

      t.timestamps
    end

    add_index :native_push_tokens, :token, unique: true
  end
end
