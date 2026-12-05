class ProfessorMailer < ApplicationMailer
  def codigo(professor, codigo)
    @professor = professor
    @codigo = codigo
    mail(to: professor.email, subject: "Código para entrar no Maestro")
  end
end
