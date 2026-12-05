class CreatePendingActions < ActiveRecord::Migration[8.1]
  def change
    create_table :pending_actions do |t|
      t.references :professor, null: false, foreign_key: true
      t.string :tool, null: false
      t.json :payload, null: false, default: {}
      t.text :summary, null: false
      t.string :status, null: false, default: "pending"
      t.datetime :confirmed_at

      t.timestamps
    end
  end
end
