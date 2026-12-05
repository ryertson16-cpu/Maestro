module Professors
  class RegistrationsController < Devise::RegistrationsController
    before_action :configure_sign_up_params, only: :create

    def new
      session[:indicacao] = params[:indicacao] if params[:indicacao].present?
      super
    end

    def after_sign_up_path_for(resource)
      code = session.delete(:indicacao)
      if code.present?
        referrer = Professor.find_by(referral_code: code)
        resource.update_column(:referred_by_id, referrer.id) if referrer && referrer.id != resource.id
      end
      session[:maestro_login_alerts] = true
      root_path
    end

    private

    def configure_sign_up_params
      devise_parameter_sanitizer.permit(:sign_up, keys: %i[name])
    end
  end
end
