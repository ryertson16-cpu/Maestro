class PortalResponsavel::ConvitesController < PortalResponsavel::BaseController
  skip_before_action :autenticar_responsavel!
  skip_before_action :exigir_troca_de_senha

  def show
    @convite = GuardianInvitation.find_by(token: params[:token])
    if params[:espera].present? && @convite&.used_at.present?
      redirect_to responsavel_entrar_path(cadastro: "confirmado")
      return
    end
    @pedir_senha = pedir_senha?
    @numero_lira = Lira.whatsapp_number
  end

  def status
    convite = GuardianInvitation.find_by(token: params[:token])
    render json: { confirmado: convite&.used_at.present? }
  end

  def update
    @convite = convite_aberto
    return if performed?

    resultado = Responsaveis::Convite.receber_dados(@convite, params)
    if resultado[:erro]
      flash.now[:alert] = resultado[:erro]
      render :show, status: :unprocessable_entity
      return
    end

    @pedir_senha = resultado[:pedir_senha]
    render :show
  end

  def confirm
    @convite = convite_aberto
    return if performed?

    resultado = Responsaveis::Confirmacao.conferir_cadastro(@convite, params[:codigo])
    if resultado[:ok]
      redirect_to responsavel_entrar_path(cadastro: "confirmado"), notice: "Cadastro confirmado."
    else
      flash.now[:alert] = resultado[:erro]
      render :show, status: :unprocessable_entity
    end
  end

  def senha
    @convite = convite_aberto
    return if performed?

    resultado = Responsaveis::Convite.confirmar_senha(@convite, params[:senha_conta])
    if resultado[:ok]
      redirect_to responsavel_entrar_path, notice: "Filho vinculado. Entre com seu CPF e sua senha."
    else
      @pedir_senha = true
      flash.now[:alert] = resultado[:erro]
      render :show, status: :unprocessable_entity
    end
  end

  def resend
    @convite = convite_aberto
    return if performed?

    unless @convite.pode_reenviar?
      flash.now[:alert] = "Espere 60 segundos para enviar outro código."
      render :show, status: :unprocessable_entity
      return
    end

    resultado = Responsaveis::Confirmacao.reenviar_cadastro(@convite)
    if resultado[:erro]
      flash.now[:alert] = resultado[:erro]
      render :show, status: :unprocessable_entity
      return
    end

    render :show
  end

  def clear
    @convite = convite_aberto
    return if performed?

    @convite.limpar_rascunho!
    redirect_to responsavel_convite_path(@convite.token)
  end

  private

  def convite_aberto
    convite = GuardianInvitation.find_by(token: params[:token])
    if convite.blank? || !convite.aberto?
      @convite = convite
      render :show, status: :unprocessable_entity
      return
    end
    convite
  end

  def pedir_senha?
    return false if @convite.blank? || @convite.cpf.blank? || @convite.codigo_pendente?

    Responsavel.exists?(cpf: @convite.cpf)
  end
end
