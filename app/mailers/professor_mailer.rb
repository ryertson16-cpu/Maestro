class ProfessorMailer < ApplicationMailer
  def codigo(professor, codigo)
    @codigo = codigo
    mail(to: professor.email, subject: "Seu código do Maestro: #{codigo}")
  end
end
