class LessonPlanTemplate < ApplicationRecord
  belongs_to :professor
  belongs_to :course, optional: true
  has_many :lessons, dependent: :nullify

  validates :title, presence: true
  validates :sequence_position, numericality: { only_integer: true, greater_than: 0 }

  before_validation :assign_sequence, on: :create

  def apply_to(lesson)
    lesson.theme = theme.presence || title
    lesson.objective = objective if objective.present?
    lesson.content = content if content.present?
    metodologia = [methodology.presence, evaluation.present? ? "Avaliação: #{evaluation}" : nil].compact.join("\n\n")
    lesson.methodology = metodologia if metodologia.present?
    lesson.skills = skills.presence || skill_codes if skills.present? || skill_codes.present?
    lesson.course_id = course_id if course_id.present? && lesson.course_id.blank?
    lesson.lesson_plan_template = self
  end

  private

  def assign_sequence
    return if sequence_position.to_i.positive?

    last = professor.lesson_plan_templates.maximum(:sequence_position).to_i
    self.sequence_position = last + 1
  end
end
