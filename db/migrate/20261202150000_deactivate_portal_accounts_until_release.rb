class DeactivatePortalAccountsUntilRelease < ActiveRecord::Migration[8.1]
  def up
    change_column_default :portal_accounts, :active, from: true, to: false
    execute "UPDATE portal_accounts SET active = false"
  end

  def down
    change_column_default :portal_accounts, :active, from: false, to: true
  end
end
