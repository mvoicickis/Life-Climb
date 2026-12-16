class AddVibrationEnabledToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :vibration_enabled, :boolean, null: false, default: true
  end
end
