class AddDeliveryDecisionToActivitySubmissions < ActiveRecord::Migration[8.1]
  def change
    add_column :activity_submissions, :delivery_decision, :string
  end
end
