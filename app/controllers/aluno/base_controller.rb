class Aluno::BaseController < ApplicationController
  layout "aluno"

  helper_method :current_portal_account

  before_action :autenticar_aluno!
  before_action :exigir_troca_de_senha

  private

  def current_portal_account
    return @current_portal_account if defined?(@current_portal_account)

    @current_portal_account = nil
  end

  def autenticar_aluno!
    tinha = session[:portal_account_id].present?
    conta = PortalAccount.find_by(id: session[:portal_account_id]) if tinha
    if conta && PortalAccounts::Acesso.pode_entrar?(conta) &&
       PortalAccounts::Sessao.aceita?(session, conta, id_key: :portal_account_id)
      PortalAccounts::Sessao.tocar!(session, id_key: :portal_account_id)
      @current_portal_account = conta
      return
    end

    PortalAccounts::Sessao.limpar!(session, id_key: :portal_account_id) if tinha
    @current_portal_account = nil
    redirect_to aluno_entrar_path, alert: (tinha ? "Sua sessão expirou." : "Entre para ver o portal.")
  end

  def exigir_troca_de_senha
    return unless Maestro::PortalConfig.forcar_troca_senha
    return unless current_portal_account&.must_change_password?

    redirect_to aluno_trocar_senha_path
  end

  def entrar_no_portal(conta)
    PortalAccounts::Sessao.registrar!(session, conta, id_key: :portal_account_id)
    @current_portal_account = conta
    conta.portal_acessos.create!(
      ip: request.remote_ip,
      user_agent: request.user_agent.to_s.first(500)
    )
    conta.update_columns(last_sign_in_at: Time.current, last_sign_in_ip: request.remote_ip)
  end
end
