class AddActivitiesRemovedAtToEnrollments < ActiveRecord::Migration[8.1]
  def change
    add_column :enrollments, :activities_removed_at, :datetime
  end
end