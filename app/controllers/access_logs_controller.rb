class AccessLogsController < ApplicationController
  before_action :authenticate_professor!

  def index
    @events = current_professor.audit_events.order(created_at: :desc).limit(80)
  end

  def export
    events = current_professor.audit_events.order(created_at: :desc).limit(200)
    AccessLog.record!(professor: current_professor, action: "exportou_meus_dados")
    payload = {
      nome: current_professor.name,
      email: current_professor.email,
      cpf: helpers.cpf_mascarado(current_professor.cpf),
      acessos: events.map { |event|
        {
          quando: event.created_at.iso8601,
          acao: AccessLog.label(event.action),
          detalhe: event.details
        }
      }
    }
    send_data JSON.pretty_generate(payload),
              filename: "meus-dados-maestro.json",
              type: "application/json",
              disposition: "attachment"
  end
end
