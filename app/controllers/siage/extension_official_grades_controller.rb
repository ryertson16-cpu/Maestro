module Siage
  class ExtensionOfficialGradesController < ApplicationController
    skip_forgery_protection
    skip_before_action :load_login_pending_toasts
    skip_before_action :tick_local_automations
    skip_before_action :tick_due_reminders

    def create
      professor = extension_professor
      unless professor
        return render json: { ok: false, error: "unauthorized" }, status: :unauthorized
      end

      import = OfficialGradeIntake.call(professor: professor, payload: payload_da_extensao)
      render json: {
        ok: import.preview["ok"] != false,
        status: import.status,
        error: import.error_message,
        titulo: import.preview["titulo"],
        review_url: "#{request.base_url}#{siage_official_grades_path}"
      }
    end

    private

    def extension_professor
      token = request.headers["X-Maestro-Token"].presence || params[:token]
      ExtensionToken.professor_for(token) || (professor_signed_in? ? current_professor : nil)
    end

    def payload_da_extensao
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
  end
end