module Coordination
  class PanelsController < ApplicationController
    before_action :authenticate_professor!
    before_action :exigir_coordenacao

    def show
      @painel = Coordination::Painel.call(current_professor)
      return unless request.format.pdf?

      send_data Coordination::PainelPdf.new(@painel).render,
                filename: "coordenacao-#{@painel["generated_on"]}.pdf",
                type: "application/pdf",
                disposition: "attachment"
    end

    private

    def exigir_coordenacao
      return if current_professor.coordinator?

      redirect_to settings_path, alert: "O Maestro Gestão abre quando esta conta é marcada como coordenação, na escola."
    end
  end
end
