class AddWhatsappConfirmationText < ActiveRecord::Migration[8.1]
  def change
    add_column :guardian_invitations, :codigo_texto, :string
    add_column :responsaveis, :reset_codigo_texto, :string
    add_column :responsaveis, :reset_verified_at, :datetime
  end
end
