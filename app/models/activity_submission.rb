class ActivitySubmission < ApplicationRecord
  DECISIONS = %w[not_delivered waived].freeze

  belongs_to :activity
  belongs_to :student
  belongs_to :professor

  has_one_attached :card_photo
  has_one_attached :marked_photo

  validates :activity_id,
            uniqueness: {
              scope: :student_id,
              message: "já possui um registro para este aluno"
            }

  validates :delivery_decision, inclusion: { in: DECISIONS }, allow_nil: true

  validates :score,
            numericality: {
              greater_than_or_equal_to: 0,
              less_than_or_equal_to: 10
            },
            allow_nil: true

  validate :student_belongs_to_activity_classroom

  before_save :clear_missed_exam_when_scored

  def status
    return :waived if delivery_decision == "waived"
    return :missed_exam if missed_exam? && score.blank?

    return :delivered if submitted_on.present? &&
                          submitted_on <= activity.due_date

    return :delivered_late if submitted_on.present? &&
                               submitted_on > activity.due_date

    return :not_delivered if Date.current > activity.due_date

    :in_progress
  end

  def status_label
    {
      delivered: "Entregue",
      delivered_late: "Entregue com Atraso",
      in_progress: "Em Andamento",
      not_delivered: "Não Entregou",
      missed_exam: "Aluno faltou a prova",
      waived: "Dispensada"
    }.fetch(status)
  end

  private

  def clear_missed_exam_when_scored
    self.missed_exam = false if score.present?
  end

  def student_belongs_to_activity_classroom
    return if activity.blank? || student.blank?

    classroom = activity.lesson.classroom

    return if classroom.students.exists?(student.id)

    errors.add(
      :student,
      "não pertence à turma desta atividade"
    )
  end
end