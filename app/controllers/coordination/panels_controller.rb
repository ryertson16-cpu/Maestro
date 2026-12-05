module Coordination
  class PanelsController < ApplicationController
    before_action :authenticate_professor!
    before_action :exigir_coordenacao

    def show
      @painel = Coordination::Painel.call(current_professor)
      return unless request.format.pdf?

      send_data Coordination::PainelPdf.new(@painel).render,
                filename: "gestao-#{@painel["generated_on"]}.pdf",
                type: "application/pdf",
                disposition: "attachment"
    end

    def turma
      @painel = Coordination::Painel.call(current_professor)
      @turma = Array(@painel["turmas"]).find do |item|
        item["key"] == params[:turma].to_s && item["year"].to_s == params[:ano].to_s
      end
      redirect_to coordenacao_path, alert: "Essa turma não está na escola." if @turma.blank?
    end

    private

    def exigir_coordenacao
      return if current_professor.coordinator?

      redirect_to settings_path, alert: "O Maestro Gestão abre quando esta conta é marcada como coordenação, na escola."
    end
  end
end
