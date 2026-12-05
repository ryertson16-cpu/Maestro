module Lira
  class ActionsController < ApplicationController
    before_action :authenticate_professor!

    def confirm
      action = current_professor.pending_actions.find(params[:id])
      message = Lira::Actions.confirm!(action)
      redirect_to lira_path, notice: message
    end

    def cancel
      action = current_professor.pending_actions.find(params[:id])
      action.update!(status: "cancelled") if action.pending?
      redirect_to lira_path, notice: "Ação cancelada. Nada foi alterado."
    end
  end
end
