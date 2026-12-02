class PortalAccount < ApplicationRecord
  has_secure_password validations: false

  has_many :students, dependent: :nullify
  has_many :responsavel_alunos, dependent: :destroy
  has_many :portal_acessos, as: :acessavel, dependent: :delete_all

  validates :full_name, :login_normalizado, presence: true
  validates :password, length: { minimum: 1 }, allow_nil: true

  scope :ativas, -> { where(active: true) }

  def resetar_senha_inicial!
    update!(
      password: PortalAccounts::Nome.senha_inicial(full_name),
      must_change_password: true,
      session_version: session_version.to_i + 1
    )
  end

  def escolas
    students.includes(professor: :school).select { |aluno| PortalAccounts::Acesso.matriculas_liberadas(aluno).exists? }
            .filter_map { |aluno| aluno.professor.school&.name }.uniq
  end

  def turmas_ativas
    Enrollment.where(student_id: students.select(:id), status: "active")
              .includes(classroom: :grade_level)
              .filter_map(&:classroom)
              .uniq
              .select(&:portal_ativo?)
  end
end
