class CreateOfficialGrades < ActiveRecord::Migration[8.1]
  def change
    create_table :official_grades do |t|
      t.references :student, null: false, foreign_key: true
      t.references :classroom, null: false, foreign_key: true
      t.references :course, foreign_key: true
      t.string :disciplina, null: false
      t.string :disciplina_key, null: false
      t.integer :bimester, null: false
      t.decimal :unit1_score, precision: 4, scale: 1
      t.decimal :unit1_recovery, precision: 4, scale: 1
      t.decimal :unit2_score, precision: 4, scale: 1
      t.decimal :unit2_recovery, precision: 4, scale: 1
      t.decimal :unit3_score, precision: 4, scale: 1
      t.decimal :unit3_recovery, precision: 4, scale: 1
      t.decimal :global_recovery, precision: 4, scale: 1
      t.decimal :period_average, precision: 4, scale: 1
      t.string :source, null: false, default: "siage"
      t.datetime :imported_at, null: false
      t.bigint :imported_by_professor_id, null: false
      t.timestamps
    end

    add_index :official_grades,
              [ :student_id, :classroom_id, :disciplina_key, :bimester ],
              unique: true,
              name: "index_official_grades_on_student_class_subject_bimester"
    add_foreign_key :official_grades, :professors, column: :imported_by_professor_id
    add_check_constraint :official_grades, "bimester BETWEEN 1 AND 4", name: "official_grades_bimester_range"

    create_table :official_grade_imports do |t|
      t.references :professor, null: false, foreign_key: true
      t.string :status, null: false, default: "pending_review"
      t.json :payload, null: false, default: {}
      t.json :preview, null: false, default: {}
      t.text :error_message
      t.datetime :applied_at
      t.timestamps
    end

    add_index :official_grade_imports, [ :professor_id, :created_at ]

    create_table :audit_events do |t|
      t.references :professor, foreign_key: true
      t.string :action, null: false
      t.string :subject_type
      t.integer :subject_id
      t.json :details, null: false, default: {}
      t.timestamps
    end
  end
end