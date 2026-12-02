class PortalResponsavel::PasswordResetsController < PortalResponsavel::BaseController
  skip_before_action :autenticar_responsavel!
  skip_before_action :exigir_troca_de_senha

  def new
    @conta = conta_do_reset
    @enviado = @conta.present?
  end

  def create
    conta = Responsavel.find_by(cpf: Responsavel.digitos(params[:cpf]))
    if conta&.whatsapp.present?
      conta.enviar_codigo_de_recuperacao!
      session[:responsavel_reset_id] = conta.id
      redirect_to responsavel_esqueci_path
    else
      session.delete(:responsavel_reset_id)
      @enviado = true
      render :new
    end
  end

  def resend
    conta = conta_do_reset
    if conta.blank?
      redirect_to responsavel_esqueci_path, alert: "Peça o código de novo."
      return
    end
    unless conta.pode_reenviar_recuperacao?
      redirect_to responsavel_esqueci_path, alert: "Espere 60 segundos para enviar outro código."
      return
    end

    conta.enviar_codigo_de_recuperacao!
    redirect_to responsavel_esqueci_path
  end

  def status
    conta = conta_do_reset
    render json: { verificado: conta&.recuperacao_verificada? || false }
  end

  def confirm
    conta = conta_do_reset
    unless conta&.recuperacao_verificada?
      @enviado = true
      @conta = conta
      flash.now[:alert] = "Confirme pelo WhatsApp antes de trocar a senha."
      render :new, status: :unprocessable_entity
      return
    end

    senha = params[:senha].to_s
    if senha.length < 6 || senha != params[:senha_confirmacao].to_s
      @enviado = true
      @conta = conta
      flash.now[:alert] = "A nova senha precisa ter pelo menos 6 caracteres e a confirmação igual."
      render :new, status: :unprocessable_entity
      return
    end

    conta.update!(
      password: senha,
      must_change_password: false,
      session_version: conta.session_version.to_i + 1,
      reset_codigo_texto: nil,
      reset_code_sent_at: nil,
      reset_verified_at: nil,
      reset_attempts: 0
    )
    session.delete(:responsavel_reset_id)
    redirect_to responsavel_entrar_path, notice: "Senha alterada. Entre com o CPF e a nova senha."
  end

  private

  def conta_do_reset
    Responsavel.find_by(id: session[:responsavel_reset_id])
  end
end
