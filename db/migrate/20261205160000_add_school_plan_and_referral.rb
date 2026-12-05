class AddSchoolPlanAndReferral < ActiveRecord::Migration[8.1]
  def change
    add_column :subscriptions, :covers_school, :boolean, default: false, null: false
    add_column :professors, :referral_code, :string
    add_column :professors, :referred_by_id, :integer
    add_column :professors, :referral_rewarded_at, :datetime
    add_index :professors, :referral_code, unique: true
    add_index :professors, :referred_by_id
  end
end
