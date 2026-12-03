module Siage
  class ExtensionBindingsController < ApplicationController
    skip_forgery_protection
    skip_before_action :load_login_pending_toasts
    skip_before_action :tick_local_automations
    skip_before_action :tick_due_reminders

    def index
      professor = extension_professor
      unless professor
        return render json: { ok: false, error: "unauthorized" }, status: :unauthorized
      end

      vinculos = professor.siage_classroom_bindings.includes(:classroom).order(:turma_name).map do |item|
        {
          siage_turma_id: item.siage_turma_id.to_s,
          turma: item.classroom&.name.presence || item.turma_name,
          componente: item.componente.to_s
        }
      end
      render json: { ok: true, vinculos: vinculos }
    end

    private

    def extension_professor
      token = request.headers["X-Maestro-Token"].presence || params[:token]
      ExtensionToken.professor_for(token) || (professor_signed_in? ? current_professor : nil)
    end
  end
end
