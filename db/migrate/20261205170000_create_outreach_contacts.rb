class CreateOutreachContacts < ActiveRecord::Migration[8.1]
  def change
    create_table :outreach_contacts do |t|
      t.references :professor, null: false, foreign_key: true
      t.references :student, null: false, foreign_key: true
      t.string :channel, null: false, default: "registro"
      t.datetime :contacted_at, null: false
      t.text :note

      t.timestamps
    end
  end
end
