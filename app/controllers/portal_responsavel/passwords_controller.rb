class PortalResponsavel::PasswordsController < PortalResponsavel::BaseController
  skip_before_action :exigir_troca_de_senha

  def edit
  end

  def update
    senha = params[:senha].to_s
    if senha.length < 6
      flash.now[:alert] = "Use uma senha com pelo menos 6 caracteres."
      render :edit, status: :unprocessable_entity
      return
    end

    if senha != params[:senha_confirmacao].to_s
      flash.now[:alert] = "A confirmação não é igual à senha."
      render :edit, status: :unprocessable_entity
      return
    end

    current_responsavel.update!(password: senha, must_change_password: false)
    redirect_to responsavel_root_path, notice: "Senha alterada."
  end
end
