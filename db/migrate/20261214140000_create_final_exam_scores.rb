class CreateFinalExamScores < ActiveRecord::Migration[8.1]
  def change
    create_table :final_exam_scores do |t|
      t.references :student, null: false, foreign_key: true
      t.references :classroom, null: false, foreign_key: true
      t.references :professor, null: false, foreign_key: true
      t.decimal :score, precision: 3, scale: 1, null: false
      t.timestamps
    end

    add_index :final_exam_scores, [ :student_id, :classroom_id ], unique: true
    add_check_constraint :final_exam_scores, "score >= 0 AND score <= 10", name: "final_exam_scores_score_between_zero_and_ten"
  end
end