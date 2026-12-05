class AddTrendToCouncilNotes < ActiveRecord::Migration[8.1]
  def change
    add_column :council_notes, :trend, :string
    add_column :council_notes, :previous_snapshot, :json, default: {}, null: false
  end
end
