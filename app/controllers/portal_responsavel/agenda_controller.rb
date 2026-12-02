class PortalResponsavel::AgendaController < PortalResponsavel::BaseController
  def show
    filhos = current_responsavel.filhos_visiveis
    conta = if params[:filho].present?
      filhos.find { |filho| filho.id.to_s == params[:filho].to_s }
    else
      filhos.first
    end
    raise ActiveRecord::RecordNotFound if conta.blank?

    send_data PortalAluno::Agenda.ics(PortalAluno::Resumo.call(conta)),
              filename: "agenda.ics",
              type: "text/calendar; charset=utf-8",
              disposition: "attachment"
  end
end