class PortalResponsavel::PainelController < PortalResponsavel::BaseController
  def show
    GuardianDigestJob.perform_later(Date.current.iso8601) if Date.current.monday?
    @filhos = current_responsavel.filhos_visiveis
    if params[:filho].present?
      @conta = @filhos.find { |filho| filho.id.to_s == params[:filho].to_s }
      raise ActiveRecord::RecordNotFound if @conta.blank?
    else
      @conta = @filhos.first
    end
    @resumo = PortalAluno::Resumo.call(@conta) if @conta
  end

  def resumo
    current_responsavel.update!(email_resumo: params[:email_resumo].to_s == "1")
    redirect_to responsavel_root_path, notice: "Preferência de e-mail atualizada."
  end
end
