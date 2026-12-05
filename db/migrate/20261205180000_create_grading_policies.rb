class CreateGradingPolicies < ActiveRecord::Migration[8.1]
  def change
    create_table :grading_policies do |t|
      t.references :course, null: false, foreign_key: true, index: { unique: true }
      t.json :weights, null: false, default: {}
      t.string :rec_rule, null: false, default: "substitui"
      t.boolean :late_counts, null: false, default: false

      t.timestamps
    end
  end
end
