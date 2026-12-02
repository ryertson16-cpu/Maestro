class PortalResponsavel::PasswordResetsController < PortalResponsavel::BaseController
  skip_before_action :autenticar_responsavel!
  skip_before_action :exigir_troca_de_senha

  def new
    @conta = conta_do_reset
    @pedido = session[:responsavel_reset_oculto].present?
    @enviado = @conta.present? || @pedido
  end

  AVISO = "Se o CPF estiver cadastrado, enviamos um código para o e-mail informado no cadastro."

  def create
    conta = Responsavel.find_by(cpf: Responsavel.digitos(params[:cpf]))
    if conta && Responsaveis::Confirmacao.pode_recuperar?(conta) && Responsaveis::Confirmacao.enviar_recuperacao(conta)[:ok]
      session[:responsavel_reset_id] = conta.id
      session.delete(:responsavel_reset_oculto)
    else
      session.delete(:responsavel_reset_id)
      session[:responsavel_reset_oculto] = true
    end
    redirect_to responsavel_esqueci_path, notice: AVISO
  end

  def resend
    conta = conta_do_reset
    if conta.blank?
      redirect_to responsavel_esqueci_path, notice: AVISO
      return
    end
    unless conta.pode_reenviar_recuperacao?
      redirect_to responsavel_esqueci_path, alert: "Espere 60 segundos para enviar outro código."
      return
    end

    resultado = Responsaveis::Confirmacao.enviar_recuperacao(conta)
    if resultado[:erro]
      redirect_to responsavel_esqueci_path, alert: resultado[:erro]
      return
    end

    redirect_to responsavel_esqueci_path, notice: AVISO
  end

  def verificar
    conta = conta_do_reset
    resultado = Responsaveis::Confirmacao.conferir_recuperacao(conta, params[:codigo])
    if resultado[:ok]
      redirect_to responsavel_esqueci_path
    else
      @enviado = true
      @conta = conta
      flash.now[:alert] = resultado[:erro]
      render :new, status: :unprocessable_entity
    end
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
      flash.now[:alert] = "Confirme o código antes de trocar a senha."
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
      reset_code_digest: nil,
      reset_code_sent_at: nil,
      reset_verified_at: nil,
      reset_attempts: 0
    )
    session.delete(:responsavel_reset_id)
    session.delete(:responsavel_reset_oculto)
    redirect_to responsavel_entrar_path, notice: "Senha alterada. Entre com o CPF e a nova senha."
  end

  private

  def conta_do_reset
    Responsavel.find_by(id: session[:responsavel_reset_id])
  end
end
