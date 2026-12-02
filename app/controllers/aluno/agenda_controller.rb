class Aluno::AgendaController < Aluno::BaseController
  def show
    send_data PortalAluno::Agenda.ics(PortalAluno::Resumo.call(current_portal_account)),
              filename: "agenda.ics",
              type: "text/calendar; charset=utf-8",
              disposition: "attachment"
  end
end