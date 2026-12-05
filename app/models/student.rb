class Student < ApplicationRecord
  belongs_to :professor
  belongs_to :portal_account, optional: true

  has_many :enrollments, dependent: :restrict_with_error
  has_many :outreach_contacts, dependent: :destroy

  def siage_preview(period, classroom:)
    Grades::SiagePreview.call(student: self, classroom: classroom, bimester: period)
  end
  has_many :classrooms, through: :enrollments
  has_many :attendance_records, through: :enrollments

  has_many :activity_recipients, dependent: :destroy
  has_many :activity_submissions, dependent: :delete_all
  has_many :activity_exam_assignments, dependent: :delete_all
  has_many :activity_pending_cards, dependent: :nullify
  has_many :enem_simulado_sheets, dependent: :destroy
  has_many :council_notes, dependent: :delete_all
  has_many :student_occurrences, dependent: :delete_all
  has_many :recovery_grades, dependent: :delete_all

  has_one_attached :photo

  belongs_to :course, optional: true

  # Associação antiga mantida apenas para preservar a coluna classroom_id
  # existente na tabela students.
  belongs_to :legacy_classroom,
             class_name: "Classroom",
             foreign_key: :classroom_id,
             optional: true

  validates :name, presence: true

  validates :registration_number,
            uniqueness: {
              scope: :professor_id,
              allow_blank: true
            }

  validate :course_belongs_to_professor
  validate :legacy_classroom_belongs_to_professor

  after_commit :vincular_conta_do_portal, on: %i[create update]

  def destroy_with_history!
    transaction do
      ActivityExamAssignment.where(student_id: id).delete_all
      ActivityPendingCard.where(student_id: id).update_all(student_id: nil)
      ActivitySubmission.where(student_id: id).delete_all
      ActivityRecipient.where(student_id: id).delete_all
      CouncilNote.where(student_id: id).delete_all
      StudentOccurrence.where(student_id: id).delete_all
      RecoveryGrade.where(student_id: id).delete_all
      EnemSimuladoSheet.where(student_id: id).find_each do |sheet|
        sheet.card_pdf.purge if sheet.card_pdf.attached?
        sheet.delete
      end

      enrollment_ids = Enrollment.where(student_id: id).pluck(:id)
      AttendanceRecord.where(enrollment_id: enrollment_ids).delete_all
      Enrollment.where(student_id: id).delete_all
      OfficialGrade.where(student_id: id).delete_all
      OutreachContact.where(student_id: id).delete_all

      photo.purge if photo.attached?
      conta_id = portal_account_id
      delete
      apagar_conta_do_portal_se_sozinha!(conta_id)
    end
  end

  def destroy_classroom_history!(classroom)
    transaction do
      enrollment = enrollments.find_by!(classroom: classroom)
      activity_ids = Activity.joins(:lesson).where(lessons: { classroom_id: classroom.id }).select(:id)

      ActivitySubmission.where(student_id: id, activity_id: activity_ids).delete_all
      ActivityRecipient.where(student_id: id, activity_id: activity_ids).delete_all
      ActivityExamAssignment.where(student_id: id, activity_id: activity_ids).delete_all
      ActivityPendingCard.where(student_id: id, activity_id: activity_ids).delete_all
      OfficialGrade.where(student_id: id, classroom_id: classroom.id).delete_all
      RecoveryGrade.where(student_id: id, classroom_id: classroom.id).delete_all
      CouncilNote.where(student_id: id, classroom_id: classroom.id).delete_all
      EnemSimuladoSheet.where(student_id: id, classroom_id: classroom.id).find_each do |sheet|
        sheet.card_pdf.purge if sheet.card_pdf.attached?
        sheet.delete
      end
      AttendanceRecord.where(enrollment_id: enrollment.id).delete_all
      enrollment.delete

      if enrollments.reload.none?
        destroy_with_history!
      else
        PortalAccounts::Acesso.liberar_conta_se_turma_ativa!(self)
      end
    end
  end

  private

  def vincular_conta_do_portal
    PortalAccounts::Vincular.call(self)
  end

  def apagar_conta_do_portal_se_sozinha!(conta_id)
    return if conta_id.blank?
    return if Student.where(portal_account_id: conta_id).exists?

    GuardianInvitation.where(portal_account_id: conta_id).delete_all
    PortalAccount.find_by(id: conta_id)&.destroy
  end

  def course_belongs_to_professor
    return if course.blank? || professor.blank?
    return if course.professor_id == professor_id

    errors.add(:course, "não pertence ao professor atual")
  end

  def legacy_classroom_belongs_to_professor
    return if legacy_classroom.blank? || professor.blank?
    return if legacy_classroom.professor_id == professor_id

    errors.add(:classroom, "não pertence ao professor atual")
  end
end