class PortalResponsavel::SessionsController < PortalResponsavel::BaseController
  LIMITE_DE_LOGIN = ActiveSupport::Cache::MemoryStore.new

  skip_before_action :autenticar_responsavel!
  skip_before_action :exigir_troca_de_senha

  rate_limit to: 10,
             within: 3.minutes,
             only: :create,
             name: "responsavel-login",
             store: LIMITE_DE_LOGIN,
             by: -> { "#{request.remote_ip}:#{Responsavel.digitos(params[:cpf])}" },
             with: -> {
               Rails.logger.info("[portal] login de responsavel bloqueado por excesso de tentativas ip=#{request.remote_ip}")
               redirect_to responsavel_entrar_path, alert: "Muitas tentativas. Espere alguns minutos e tente de novo."
             }

  def new
  end

  def create
    conta = responsavel_autenticado
    if conta.blank?
      flash.now[:alert] = "CPF ou senha incorretos."
      render :new, status: :unprocessable_entity
      return
    end

    entrar_no_portal(conta)
    if Maestro::PortalConfig.forcar_troca_senha && conta.must_change_password?
      redirect_to responsavel_trocar_senha_path
    else
      redirect_to responsavel_root_path
    end
  end

  def destroy
    PortalAccounts::Sessao.limpar!(session, id_key: :responsavel_id)
    redirect_to responsavel_entrar_path, notice: "Você saiu do portal."
  end

  private

  def responsavel_autenticado
    cpf = Responsavel.digitos(params[:cpf])
    return if cpf.blank?

    conta = Responsavel.find_by(cpf: cpf)
    conta if conta&.authenticate(params[:senha])
  end
end
