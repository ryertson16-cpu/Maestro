class AddSessionVersionToPortalAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :portal_accounts, :session_version, :integer, null: false, default: 0
  end
end
