# frozen_string_literal: true

# A guest is a User row with no email. Existing accounts stay guest: false.
class AddGuestToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :guest, :boolean, default: false, null: false
    change_column_null :users, :email_address, true
  end
end
