class FinalExamScore < ApplicationRecord
  belongs_to :student
  belongs_to :classroom
  belongs_to :professor

  validates :score,
            numericality: {
              greater_than_or_equal_to: 0,
              less_than_or_equal_to: 10
            }

  validates :student_id, uniqueness: { scope: :classroom_id }
end