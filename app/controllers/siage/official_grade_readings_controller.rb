module Siage
  class OfficialGradeReadingsController < ApplicationController
    skip_forgery_protection
    skip_before_action :load_login_pending_toasts
    skip_before_action :tick_local_automations
    skip_before_action :tick_due_reminders

    def create
      professor = extension_professor
      unless professor
        return render json: { ok: false, error: "unauthorized" }, status: :unauthorized
      end

      import = OfficialGradeIntake.call(professor: professor, payload: payload_da_leitura, substituir: true)
      if import.preview["ok"] == false && import.error_message.to_s.include?("Não achei a turma")
        return render json: {
          ok: false,
          error: "Vincule esta turma em Trazer do SIAGE antes de importar notas."
        }, status: :unprocessable_entity
      end

      registrar_leitura(professor, import) if import.pending_review?
      pedido = professor.grade_fetch_requests.find_by(id: params[:request_id])
      atualizou_pedido = false
      if pedido && import.pending_review?
        contagem = Array(import.preview["linhas"]).size
        pedido.update!(
          status: "ready",
          stage: "read",
          message: "#{contagem} alunos lidos",
          official_grade_import: import,
          stage_started_at: Time.current
        )
        atualizou_pedido = true
      end
      registrar_busca(professor, import) if import.pending_review? && !atualizou_pedido
      render json: {
        ok: import.preview["ok"] != false,
        status: import.status,
        error: import.error_message,
        titulo: import.preview["titulo"],
        review_url: "#{request.base_url}#{siage_official_grades_path}"
      }, status: import.pending_review? ? :ok : :unprocessable_entity
    end

    private

    def extension_professor
      token = request.headers["X-Maestro-Token"].presence || params[:token]
      ExtensionToken.professor_for(token) || (professor_signed_in? ? current_professor : nil)
    end

    def payload_da_leitura
      bruto = params[:payload]
      if bruto.is_a?(String)
        return JSON.parse(bruto)
      end

      origem = bruto.respond_to?(:to_unsafe_h) ? bruto.to_unsafe_h : params.to_unsafe_h
      {
        "siage_turma_id" => origem["siage_turma_id"],
        "componente" => origem["componente"],
        "bimester" => origem["bimester"] || origem["bimestre"],
        "rows" => Array(origem["rows"]).map { |linha| linha.respond_to?(:to_unsafe_h) ? linha.to_unsafe_h : linha.to_h }
      }
    rescue JSON::ParserError
      {}
    end

    def registrar_leitura(professor, import)
      sala = professor.classrooms.find_by(id: import.preview["classroom_id"])
      return if sala.blank?

      nota = "#{import.preview["titulo"]} · #{Array(import.preview["linhas"]).size} alunos"
      leitura = SiageShipment.where(
        professor: professor,
        classroom: sala,
        kind: "official_grades",
        bimester: import.preview["bimester"]
      ).newest.first
      if leitura
        leitura.update!(status: "exported", exported_at: Time.current, notes: nota)
      else
        criada = SiageShipment.record!(
          professor: professor,
          classroom: sala,
          kind: "official_grades",
          bimester: import.preview["bimester"],
          status: "exported",
          filename: "notas oficiais"
        )
        criada.update!(notes: nota)
      end
    end

    def registrar_busca(professor, import)
      sala = professor.classrooms.find_by(id: import.preview["classroom_id"])
      return if sala.blank?

      contagem = Array(import.preview["linhas"]).size
      professor.grade_fetch_requests.create!(
        classroom: sala,
        bimester: import.preview["bimester"],
        componente: import.preview["disciplina"],
        siage_turma_id: import.preview["siage_turma_id"],
        turma_name: sala.name,
        status: "ready",
        stage: "read",
        message: "#{contagem} #{contagem == 1 ? "aluno" : "alunos"}",
        official_grade_import: import,
        stage_started_at: Time.current,
        responded_at: Time.current
      )
    end
  end
end