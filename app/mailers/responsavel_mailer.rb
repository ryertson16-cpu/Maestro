class ResponsavelMailer < ApplicationMailer
  def recado
    @texto = params[:texto]
    @aluno = params[:aluno]
    mail to: params[:email], subject: "Maestro: presença de #{@aluno}"
  end

  def codigo
    @codigo = params[:codigo]
    mail to: params[:email], subject: "Seu código do Maestro: #{@codigo}"
  end
end