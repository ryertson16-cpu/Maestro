class SiageClassroomBinding < ApplicationRecord
  belongs_to :professor
  belongs_to :classroom
  belongs_to :course, optional: true

  validates :turma_name, presence: true

  after_commit :vincular_alunos_da_turma, on: %i[create update]

  private

  def vincular_alunos_da_turma
    return if classroom_id.blank?

    classroom.students.find_each do |aluno|
      PortalAccounts::Vincular.call(aluno)
    end
  end
end
