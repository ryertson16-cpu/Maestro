module PortalAccounts
  class Acesso
    def self.liberar_turma!(classroom)
      classroom.update!(portal_ativo: true)
      PortalAccount.where(id: contas_da_turma(classroom), bloqueado: false).update_all(active: true)
    end

    def self.desativar_turma!(classroom)
      ids = contas_da_turma(classroom)
      classroom.update!(portal_ativo: false)
      PortalAccounts::Sessao.invalidar_contas!(ids)
    end

    def self.bloquear!(conta)
      conta.update!(bloqueado: true, active: false, session_version: conta.session_version.to_i + 1)
    end

    def self.desbloquear!(conta)
      conta.update!(bloqueado: false, active: true)
    end

    def self.liberar_conta_se_turma_ativa!(student)
      conta = student.portal_account
      return if conta.blank? || conta.bloqueado?
      return unless matriculas_liberadas(student).exists?

      conta.update!(active: true) unless conta.active?
    end

    def self.pode_entrar?(conta)
      return false if conta.blank? || !conta.active? || conta.bloqueado?

      Enrollment.joins(:classroom)
                .where(student_id: conta.students.select(:id), status: "active", classrooms: { portal_ativo: true })
                .exists?
    end

    def self.turma_no_portal?(conta)
      return false if conta.blank?

      Enrollment.joins(:classroom)
                .where(student_id: conta.students.select(:id), status: "active", classrooms: { portal_ativo: true })
                .exists?
    end

    def self.contas_da_turma(classroom)
      Student.joins(:enrollments)
             .where(enrollments: { classroom_id: classroom.id, status: "active" })
             .where.not(portal_account_id: nil)
             .distinct
             .pluck(:portal_account_id)
    end

    def self.matriculas_liberadas(student)
      Enrollment.joins(:classroom)
                .where(student_id: student.id, status: "active", classrooms: { portal_ativo: true })
    end
  end
end
