module Responsaveis
  module Confirmacao
    class EmailAdapter
      TENTATIVAS = 5

      def self.reverso?
        false
      end

      def self.enviar_cadastro(convite)
        enviar_codigo(convite.email) do |codigo|
          convite.update!(
            codigo_texto: nil,
            code_digest: BCrypt::Password.create(codigo),
            code_sent_at: Time.current,
            code_attempts: 0
          )
        end
      end

      def self.reenviar_cadastro(convite)
        enviar_cadastro(convite)
      end

      def self.conferir_cadastro(convite, informado)
        return { erro: "Este convite não está mais válido." } unless convite&.aberto?
        return { erro: "Esse código já foi usado." } if convite.used_at.present?

        erro = checar(convite.code_digest, convite.code_sent_at, convite.code_attempts)
        return erro if erro

        convite.increment!(:code_attempts)
        return { erro: "Código incorreto." } unless bate?(convite.code_digest, informado)

        Responsaveis::Convite.confirmar_whatsapp(convite)
      end

      def self.pode_recuperar?(conta)
        Responsaveis::Email.valido?(conta&.email)
      end

      def self.enviar_recuperacao(conta)
        enviar_codigo(conta.email) do |codigo|
          conta.update!(
            reset_codigo_texto: nil,
            reset_code_digest: BCrypt::Password.create(codigo),
            reset_code_sent_at: Time.current,
            reset_attempts: 0,
            reset_verified_at: nil
          )
        end
      end

      def self.conferir_recuperacao(conta, informado)
        return { erro: "Código incorreto." } if conta.blank?
        return { ok: true } if conta.recuperacao_verificada?

        erro = checar(conta.reset_code_digest, conta.reset_code_sent_at, conta.reset_attempts)
        return erro if erro

        conta.increment!(:reset_attempts)
        return { erro: "Código incorreto." } unless bate?(conta.reset_code_digest, informado)

        conta.update!(reset_verified_at: Time.current)
        { ok: true }
      end

      def self.enviar_codigo(email)
        return { erro: "Informe um e-mail válido." } unless Responsaveis::Email.valido?(email)

        codigo = format("%06d", SecureRandom.random_number(1_000_000))
        return { erro: Responsaveis::Correio::MENSAGEM_FALHA } unless Responsaveis::Correio.entregar(email: email, codigo: codigo)

        yield codigo
        { ok: true }
      end

      def self.checar(digest, enviado_em, tentativas)
        return { erro: "Peça um código primeiro." } if digest.blank? || enviado_em.blank?
        return { erro: "Esse código venceu. Peça outro. Ele vale 15 minutos." } if enviado_em < Responsaveis::Codigo::VALIDADE.ago
        return { erro: "Muitas tentativas. Peça outro código." } if tentativas.to_i >= TENTATIVAS

        nil
      end

      def self.bate?(digest, informado)
        BCrypt::Password.new(digest).is_password?(informado.to_s)
      rescue BCrypt::Errors::InvalidHash
        false
      end

      private_class_method :enviar_codigo, :checar, :bate?
    end
  end
end