class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV["MAILER_FROM"].presence || "Maestro <nao-responda@cadernomaestro.com.br>" }
  layout "mailer"
end
