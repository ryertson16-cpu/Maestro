module Responsaveis
  class Correio
    MENSAGEM_FALHA = "Não conseguimos enviar o e-mail agora. Tente mais tarde."

    def self.entregar(email:, codigo:)
      registrar(email, codigo)
      ResponsavelMailer.with(email: email, codigo: codigo).codigo.deliver_now
      true
    rescue StandardError => erro
      Rails.logger.error("Falha ao enviar e-mail do portal para #{Responsaveis::Email.mascarar(email)}: #{descrever(erro, email, codigo)}")
      false
    end

    def self.registrar(email, codigo)
      mascarado = Responsaveis::Email.mascarar(email)
      if exibir_codigo_no_log?
        Rails.logger.info("Código do portal #{codigo} para #{mascarado}")
      else
        Rails.logger.info("Código do portal enviado para #{mascarado}")
      end
    end

    def self.exibir_codigo_no_log?
      Rails.env.development?
    end

    def self.descrever(erro, email, codigo)
      erro.message.to_s.gsub(codigo.to_s, "[codigo]").gsub(email.to_s, Responsaveis::Email.mascarar(email).to_s)
    end
    private_class_method :registrar, :descrever, :exibir_codigo_no_log?
  end
end