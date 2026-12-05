class AddGuardianDigestPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :responsaveis, :email_resumo, :boolean, default: true, null: false
    add_column :responsaveis, :resumo_sent_on, :date
    add_column :guardian_invitations, :email_resumo, :boolean, default: true, null: false
  end
end
