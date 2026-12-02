module Responsaveis
  module Confirmacao
    CANAIS = %w[email whatsapp sms].freeze

    module_function

    def canal
      valor = ENV.fetch("PORTAL_CONFIRMACAO_CANAL", "email").to_s
      CANAIS.include?(valor) ? valor : "email"
    end

    def adapter
      case canal
      when "whatsapp" then WhatsappReversoAdapter
      when "sms" then SmsAdapter
      else EmailAdapter
      end
    end

    def reverso?
      adapter.reverso?
    end

    def enviar_cadastro(convite)
      adapter.enviar_cadastro(convite)
    end

    def reenviar_cadastro(convite)
      adapter.reenviar_cadastro(convite)
    end

    def conferir_cadastro(convite, codigo)
      adapter.conferir_cadastro(convite, codigo)
    end

    def pode_recuperar?(conta)
      adapter.pode_recuperar?(conta)
    end

    def enviar_recuperacao(conta)
      adapter.enviar_recuperacao(conta)
    end

    def conferir_recuperacao(conta, codigo)
      adapter.conferir_recuperacao(conta, codigo)
    end
  end
end