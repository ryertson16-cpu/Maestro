class Aluno::PainelController < Aluno::BaseController
  def show
    @resumo = PortalAluno::Resumo.call(current_portal_account)
    @vinculos_responsavel = current_portal_account.responsavel_alunos.includes(:responsavel).order(created_at: :desc)
    @convites_responsavel = GuardianInvitation.abertos.where(portal_account: current_portal_account).order(created_at: :desc)
  end
end
