class Aluno::ResponsaveisController < Aluno::BaseController
  def destroy
    vinculo = current_portal_account.responsavel_alunos.find(params[:id])
    conta = vinculo.responsavel
    vinculo.destroy!
    conta.update!(session_version: conta.session_version.to_i + 1)
    redirect_to aluno_root_path, notice: "Vínculo removido. A sessão desse responsável foi encerrada."
  end
end
