class AddTwoFactorToProfessors < ActiveRecord::Migration[8.1]
  def change
    add_column :professors, :two_factor_digest, :string
    add_column :professors, :two_factor_sent_at, :datetime
    add_column :professors, :terms_accepted_at, :datetime
  end
end
