module Siage
  class OfficialGradesController < ApplicationController
    before_action :authenticate_professor!

    def show
      expires_now
      @import = current_professor.official_grade_imports.newest.first
      if @import&.pending_review?
        @preview = @import.preview
        render :review
        return
      end

      @pedido = current_professor.grade_fetch_requests.newest.first
      @pedido&.expire_if_stale!
      @turmas = current_professor.classrooms.includes(:siage_classroom_bindings, :course).order(:name)
      @auto = params[:buscar].present? && @pedido&.id == params[:buscar].to_i && @pedido.status.in?(%w[pending running])
      @handoff = GradeFetch.handoff(@pedido, request.base_url) if @auto
    end

    def create
      bruto = params[:payload].to_s
      begin
        payload = JSON.parse(bruto)
      rescue JSON::ParserError
        return falha("O JSON está inválido. Confira vírgulas e aspas.", bruto)
      end

      unless payload.is_a?(Hash)
        return falha("O JSON precisa ser um objeto com turma, componente, bimestre e linhas.", bruto)
      end

      import = OfficialGradeIntake.call(professor: current_professor, payload: payload)
      if import.pending_review?
        redirect_to siage_official_grades_path, status: :see_other
      else
        falha(import.error_message.presence || "Nenhuma nota para conferir.", bruto)
      end
    end

    def apply
      import = current_professor.official_grade_imports.newest.first
      unless import&.pending_review?
        redirect_to siage_official_grades_path, alert: "Não há notas do SIAGE para gravar."
        return
      end

      resultado = OfficialGradeImporter.new(
        professor: current_professor,
        import: import,
        escolhas: params.fetch(:escolhas, {}).to_unsafe_h
      ).call
      import.update!(status: "applied", applied_at: Time.current)
      redirect_to siage_official_grades_path,
                  status: :see_other,
                  notice: resumo_da_gravacao(resultado)
    end

    def cancel
      import = current_professor.official_grade_imports.newest.first
      import.update!(status: "cancelled") if import&.pending_review?
      redirect_to siage_official_grades_path, status: :see_other, notice: "Leitura descartada. Nada foi gravado."
    end

    def divergences
      @grupos = OfficialGradeDivergences.new(professor: current_professor).call
    end

    private

    def resumo_da_gravacao(resultado)
      [
        contar(resultado.gravados, "nota gravada", "notas gravadas"),
        contar(resultado.nomes, "nome corrigido", "nomes corrigidos"),
        contar(resultado.ignorados, "linha não gravada", "linhas não gravadas")
      ].join(" · ")
    end

    def contar(quantidade, singular, plural)
      "#{quantidade} #{quantidade == 1 ? singular : plural}"
    end

    def falha(mensagem, bruto)
      @erro = mensagem
      @payload = bruto
      expires_now
      render :show, status: :unprocessable_entity
    end
  end
end