class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV["MAILER_FROM"].presence || "Maestro <nao-responda@mail.cadernomaestro.com.br>" }
  layout "mailer"
end
