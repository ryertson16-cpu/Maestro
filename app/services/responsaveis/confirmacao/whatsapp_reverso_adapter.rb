module Responsaveis
  module Confirmacao
    class WhatsappReversoAdapter
      def self.reverso?
        true
      end

      def self.enviar_cadastro(convite)
        return { erro: "Informe o WhatsApp com DDD." } if Lira::Phone.digits(convite.whatsapp).length < 10

        convite.update!(code_digest: nil)
        convite.gerar_codigo!
        { ok: true }
      end

      def self.reenviar_cadastro(convite)
        enviar_cadastro(convite)
      end

      def self.conferir_cadastro(_convite, _codigo)
        { erro: "Confirme pelo WhatsApp." }
      end

      def self.pode_recuperar?(conta)
        Lira::Phone.digits(conta&.whatsapp).length >= 10
      end

      def self.enviar_recuperacao(conta)
        return { erro: "Informe o WhatsApp com DDD." } unless pode_recuperar?(conta)

        conta.update!(reset_code_digest: nil)
        conta.enviar_codigo_de_recuperacao!
        { ok: true }
      end

      def self.conferir_recuperacao(_conta, _codigo)
        { erro: "Confirme pelo WhatsApp." }
      end
    end
  end
end