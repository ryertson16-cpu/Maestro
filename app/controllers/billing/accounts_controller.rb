module Billing
  class AccountsController < ApplicationController
    before_action :authenticate_professor!

    def show
      @subscription = current_professor.subscription
      @full_access = current_professor.maestro_full_access?
      @referral_code = current_professor.ensure_referral_code!
      @trial_notice = Billing::Access.trial_notice(current_professor)
    end

    def create
      if params[:plan].to_s == "school"
        method = Billing::Payment.normalize(params[:payment_method]) || "pix"
        Checkout.new(current_professor).start_school!(payment_method: method)
        redirect_to assinatura_path, notice: "Plano da escola criado. O pagamento libera os professores desta escola."
        return
      end

      method = Billing::Payment.normalize(params[:payment_method]) || "pix"
      subscription = Checkout.new(current_professor).start_monthly!(payment_method: method)
      notice =
        if Billing::Config.asaas_configured?
          "Assinatura criada. Conclua o pagamento (#{Billing::Payment.label(method)}) para liberar o caderno."
        else
          "Assinatura mensal ativada neste computador (Asaas ainda não configurado)."
        end

      redirect_to assinatura_path, notice: notice
    rescue StandardError => error
      redirect_to assinatura_path, alert: error.message
    end
  end
end
