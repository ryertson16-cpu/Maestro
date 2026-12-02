class ResponsavelMailer < ApplicationMailer
  def codigo
    @codigo = params[:codigo]
    mail to: params[:email], subject: "Seu código do Maestro: #{@codigo}"
  end
end