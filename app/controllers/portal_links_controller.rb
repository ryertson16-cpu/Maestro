class PortalLinksController < ApplicationController
  before_action :authenticate_professor!

  def index
    @pendentes = current_professor.students.where(portal_account_id: nil).order(:name)
    @escolas_parecidas = PortalAccounts::EscolasParecidas.para(current_professor)
    @candidatas = {}
    @pendentes.each do |aluno|
      login = PortalAccounts::Nome.login(aluno.name)
      @candidatas[aluno.id] = PortalAccount.where(login_normalizado: login).order(:full_name).to_a
    end
  end

  def create_account
    aluno = aluno_pendente
    PortalAccounts::Vincular.criar_manual!(aluno)
    redirect_to portal_links_path, notice: "Conta criada para #{aluno.name}."
  end

  def attach
    aluno = aluno_pendente
    conta = PortalAccount.find(params[:portal_account_id])
    PortalAccounts::Vincular.vincular_manual!(aluno, conta)
    redirect_to portal_links_path, notice: "#{aluno.name} entrou na conta escolhida."
  rescue ArgumentError
    redirect_to portal_links_path, alert: "Essa conta não corresponde ao nome do aluno."
  end

  private

  def aluno_pendente
    current_professor.students.find(params[:id])
  end
end
