class PortalResponsavel::PainelController < PortalResponsavel::BaseController
  def show
    @filhos = current_responsavel.filhos_visiveis
    if params[:filho].present?
      @conta = @filhos.find { |filho| filho.id.to_s == params[:filho].to_s }
      raise ActiveRecord::RecordNotFound if @conta.blank?
    else
      @conta = @filhos.first
    end
    @resumo = PortalAluno::Resumo.call(@conta) if @conta
  end
end
