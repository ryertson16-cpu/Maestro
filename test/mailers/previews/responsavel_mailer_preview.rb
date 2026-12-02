class ResponsavelMailerPreview < ActionMailer::Preview
  def codigo
    ResponsavelMailer.with(email: "joana@gmail.com", codigo: "123456").codigo
  end
end