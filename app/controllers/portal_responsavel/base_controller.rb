class PortalResponsavel::BaseController < ApplicationController
  layout "aluno"

  helper_method :current_responsavel

  before_action :autenticar_responsavel!
  before_action :exigir_troca_de_senha

  private

  def current_responsavel
    return @current_responsavel if defined?(@current_responsavel)

    @current_responsavel = nil
  end

  def autenticar_responsavel!
    tinha = session[:responsavel_id].present?
    conta = Responsavel.find_by(id: session[:responsavel_id]) if tinha
    if conta && PortalAccounts::Sessao.aceita?(session, conta, id_key: :responsavel_id)
      PortalAccounts::Sessao.tocar!(session, id_key: :responsavel_id)
      @current_responsavel = conta
      return
    end

    PortalAccounts::Sessao.limpar!(session, id_key: :responsavel_id) if tinha
    @current_responsavel = nil
    redirect_to responsavel_entrar_path, alert: (tinha ? "Sua sessão expirou." : "Entre para ver o portal.")
  end

  def exigir_troca_de_senha
    return unless Maestro::PortalConfig.forcar_troca_senha
    return unless current_responsavel&.must_change_password?

    redirect_to responsavel_trocar_senha_path
  end

  def entrar_no_portal(conta)
    PortalAccounts::Sessao.registrar!(session, conta, id_key: :responsavel_id)
    @current_responsavel = conta
    conta.portal_acessos.create!(
      ip: request.remote_ip,
      user_agent: request.user_agent.to_s.first(500)
    )
    conta.update_columns(last_sign_in_at: Time.current, last_sign_in_ip: request.remote_ip)
  end
end
