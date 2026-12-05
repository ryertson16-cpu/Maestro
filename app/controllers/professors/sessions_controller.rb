module Professors
  class SessionsController < Devise::SessionsController
    def new
      hide_redirect_prompt
      @login_alert = flash[:alert].presence
      flash.delete(:alert) if @login_alert
      super
    end

    def after_sign_in_path_for(resource)
      session[:segundo_fator_pendente] = true
      session.delete(:segundo_fator_ok)
      session[:maestro_login_alerts] = true
      session[:segundo_fator_falhou] = !Professors::SegundoFator.enviar!(resource)
      professor_second_factor_path
    end

    private

    def hide_redirect_prompt
      prompts = [
        I18n.t("devise.failure.unauthenticated"),
        I18n.t("devise.failure.professor.unauthenticated")
      ]

      flash.delete(:alert) if prompts.include?(flash[:alert])
    end
  end
end
