module Professors
  class SecondFactorsController < ApplicationController
    before_action :authenticate_professor!
    before_action :liberar_conta_existente
    helper_method :precisa_aceite?

    def new
      @envio_falhou = session.delete(:segundo_fator_falhou)
      return if @envio_falhou

      @envio_falhou = !Professors::SegundoFator.enviar_se_preciso!(current_professor)
    end

    def create
      if precisa_aceite? && params[:aceito] != "1"
        redirect_to professor_second_factor_path, alert: "Aceite o aviso de privacidade para entrar."
        return
      end

      unless Professors::SegundoFator.valido?(current_professor, params[:codigo])
        redirect_to professor_second_factor_path, alert: "Código incorreto ou vencido. Peça outro e tente de novo."
        return
      end

      current_professor.update!(terms_accepted_at: Time.current) if current_professor.terms_accepted_at.blank?
      current_professor.update_columns(two_factor_digest: nil, two_factor_sent_at: nil)
      session.delete(:segundo_fator_pendente)
      session[:segundo_fator_ok] = true
      AccessLog.record!(professor: current_professor, action: "entrou")
      redirect_to root_path, notice: "Entrada confirmada."
    end

    def resend
      if Professors::SegundoFator.enviar!(current_professor)
        redirect_to professor_second_factor_path, notice: "Enviamos outro código. O assunto do e-mail é Seu código do Maestro."
      else
        redirect_to professor_second_factor_path, alert: "O e-mail não saiu. Espere um instante e peça outro código."
      end
    end

    private

    def precisa_aceite?
      current_professor.terms_accepted_at.blank?
    end

    def liberar_conta_existente
      return if current_professor.two_factor_required?

      session.delete(:segundo_fator_pendente)
      session[:segundo_fator_ok] = true
      redirect_to root_path
    end
  end
end
