module Responsaveis
  module Confirmacao
    class SmsAdapter
      def self.reverso?
        false
      end

      def self.enviar_cadastro(_convite)
        indisponivel
      end

      def self.reenviar_cadastro(_convite)
        indisponivel
      end

      def self.conferir_cadastro(_convite, _codigo)
        indisponivel
      end

      def self.pode_recuperar?(_conta)
        false
      end

      def self.enviar_recuperacao(_conta)
        indisponivel
      end

      def self.conferir_recuperacao(_conta, _codigo)
        indisponivel
      end

      def self.indisponivel
        { erro: "O SMS ainda não está disponível." }
      end
      private_class_method :indisponivel
    end
  end
end