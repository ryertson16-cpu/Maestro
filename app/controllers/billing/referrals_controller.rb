module Billing
  class ReferralsController < ApplicationController
    def show
      session[:indicacao] = params[:code].to_s
      redirect_to new_professor_registration_path(indicacao: params[:code])
    end
  end
end
