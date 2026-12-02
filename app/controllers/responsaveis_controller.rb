class ResponsaveisController < ApplicationController
  before_action :authenticate_professor!
  before_action :set_student

  def destroy
    vinculo = vinculo_do_aluno
    conta = vinculo.responsavel
    vinculo.destroy!
    conta.update!(session_version: conta.session_version.to_i + 1)
    redirect_to student_path(@student), notice: "Vínculo do responsável removido."
  end

  private

  def set_student
    @student = current_professor.students.find(params[:student_id])
  end

  def vinculo_do_aluno
    ResponsavelAluno.find_by!(id: params[:id], portal_account_id: @student.portal_account_id)
  end
end
