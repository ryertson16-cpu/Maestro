class AddEmailToGuardianInvitations < ActiveRecord::Migration[8.1]
  def change
    add_column :guardian_invitations, :email, :string
  end
end