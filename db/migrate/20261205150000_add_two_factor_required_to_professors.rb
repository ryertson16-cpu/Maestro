class AddTwoFactorRequiredToProfessors < ActiveRecord::Migration[8.1]
  def change
    add_column :professors, :two_factor_required, :boolean, default: false, null: false
  end
end
