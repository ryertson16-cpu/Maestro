class GuardianDigestJob < ApplicationJob
  queue_as :default

  def perform(on = nil)
    Portal::ResumoSemanal.deliver!(on: on.present? ? Date.parse(on.to_s) : Date.current)
  end
end
