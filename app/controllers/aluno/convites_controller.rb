class Aluno::ConvitesController < Aluno::BaseController
  def create
    if current_portal_account.must_change_password?
      redirect_to aluno_trocar_senha_path, alert: "Troque sua senha antes de cadastrar um responsável."
      return
    end

    resultado = GuardianInvitation.abrir_para(current_portal_account)
    if resultado[:erro]
      redirect_to aluno_root_path, alert: resultado[:erro]
    else
      redirect_to aluno_root_path(anchor: "responsaveis"), notice: "Convite criado. Envie o link para o responsável."
    end
  end

  def destroy
    convite = GuardianInvitation.abertos.find_by!(id: params[:id], portal_account_id: current_portal_account.id)
    convite.destroy!
    redirect_to aluno_root_path(anchor: "responsaveis"), notice: "Convite cancelado."
  end
end
