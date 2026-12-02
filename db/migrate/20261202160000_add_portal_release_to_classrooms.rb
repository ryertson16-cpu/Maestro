class AddPortalReleaseToClassrooms < ActiveRecord::Migration[8.1]
  def change
    add_column :classrooms, :portal_ativo, :boolean, null: false, default: false
    add_column :portal_accounts, :bloqueado, :boolean, null: false, default: false
  end
end
