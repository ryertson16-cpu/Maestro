class AddCompletedAtToBimesterActions < ActiveRecord::Migration[8.1]
  def change
    add_column :bimester_actions, :completed_at, :datetime
  end
end