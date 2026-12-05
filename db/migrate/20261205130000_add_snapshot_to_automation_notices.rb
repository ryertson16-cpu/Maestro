class AddSnapshotToAutomationNotices < ActiveRecord::Migration[8.1]
  def change
    add_column :automation_notices, :payload, :json, default: {}, null: false
    add_column :automation_rules, :silenced_until, :date
  end
end
