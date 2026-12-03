module Siage
  class GradeFetchesController < ApplicationController
    before_action :authenticate_professor!, except: :progress
    skip_forgery_protection only: :progress
    skip_before_action :load_login_pending_toasts, only: :progress
    skip_before_action :tick_local_automations, only: :progress
    skip_before_action :tick_due_reminders, only: :progress

    def create
      sala = current_professor.classrooms.find(params[:classroom_id])
      bimestre = params[:bimester].to_i
      unless (1..4).cover?(bimestre)
        redirect_to siage_official_grades_path, alert: "Escolha o bimestre de 1º a 4º."
        return
      end

      pedido = GradeFetch.open!(professor: current_professor, classroom: sala, bimester: bimestre)
      redirect_to siage_official_grades_path(buscar: pedido.id)
    rescue ActiveRecord::RecordNotFound
      redirect_to siage_official_grades_path, alert: "Turma não encontrada."
    end

    def status
      pedido = current_professor.grade_fetch_requests.newest.first
      pedido&.expire_if_stale!
      render json: estado(pedido)
    end

    def confirm
      pedido = current_professor.grade_fetch_requests.find(params[:id])
      GradeFetch.confirmar_vinculo!(pedido, params[:siage_turma_id])
      redirect_to siage_official_grades_path(buscar: pedido.id)
    rescue ActiveRecord::RecordNotFound
      redirect_to siage_official_grades_path, alert: "Pedido não encontrado."
    end

    def progress
      professor = extension_professor
      unless professor
        return render json: { ok: false, error: "unauthorized" }, status: :unauthorized
      end

      if params[:kind].to_s == "roster"
        return progresso_do_roster(professor)
      end

      pedido = professor.grade_fetch_requests.find_by(id: params[:request_id])
      unless pedido
        return render json: { ok: false, error: "Pedido não encontrado." }, status: :not_found
      end

      if params[:matches].present? && pedido.siage_turma_id.blank?
        GradeFetch.propor_vinculo!(pedido, params[:matches])
      else
        GradeFetch.advance!(
          pedido,
          stage: params[:stage].presence || pedido.stage,
          status: params[:status].presence || "running",
          message: params[:message],
          siage_turma_id: params[:siage_turma_id],
          page_url: params[:page_url],
          page_title: params[:page_title],
          detail: params[:detail]
        )
      end
      render json: { ok: true, status: pedido.status, message: pedido.message }
    end

    private

    def progresso_do_roster(professor)
      registro = professor.siage_roster_imports.where(status: "running").newest.first
      unless registro
        registro = professor.siage_roster_imports.create!(status: "running", payload: {}, stage: "entering", stage_started_at: Time.current)
      end
      if params[:status].to_s == "failed"
        registro.update!(status: "failed", error_message: params[:message].to_s, stage: params[:stage], stage_started_at: Time.current)
      else
        registro.update!(stage: params[:stage], error_message: params[:message].to_s, stage_started_at: Time.current)
      end
      render json: { ok: true, status: registro.status, message: registro.error_message }
    end

    def estado(pedido)
      return { ok: true, status: nil } if pedido.blank?

      {
        ok: true,
        status: pedido.status,
        stage: pedido.stage,
        message: pedido.texto_visivel,
        ready: pedido.status == "ready",
        failed: pedido.status == "failed",
        needs_user: pedido.status == "needs_user",
        awaiting_link: pedido.status == "awaiting_link",
        review_url: siage_official_grades_path
      }
    end

    def extension_professor
      token = request.headers["X-Maestro-Token"].presence || params[:token]
      ExtensionToken.professor_for(token) || (professor_signed_in? ? current_professor : nil)
    end
  end
end