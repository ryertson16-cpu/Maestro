class CreateGradeFetchRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :grade_fetch_requests do |t|
      t.references :professor, null: false, foreign_key: true
      t.references :classroom, foreign_key: true
      t.references :official_grade_import, foreign_key: true
      t.string :siage_turma_id
      t.string :componente
      t.string :turma_name
      t.integer :bimester, null: false
      t.string :status, null: false, default: "pending"
      t.string :stage, null: false, default: "entering"
      t.text :message
      t.json :matches
      t.datetime :stage_started_at
      t.timestamps
    end

    add_check_constraint :grade_fetch_requests, "bimester BETWEEN 1 AND 4", name: "grade_fetch_requests_bimester_range"
    add_column :siage_roster_imports, :stage, :string
    add_column :siage_roster_imports, :stage_started_at, :datetime
  end
end