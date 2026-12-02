module Responsaveis
  class WhatsappConfirmacao
    LIMITE = ActiveSupport::Cache::MemoryStore.new
    POR_NUMERO = 10
    JANELA = 15.minutes

    CONFIRMADO = "Cadastro confirmado ✅ Já pode entrar no portal"
    OUTRO_NUMERO = "Esse código foi pedido para outro número"
    EXPIRADO = "Esse código venceu. Volte à tela e gere outro. Ele vale 15 minutos."
    INEXISTENTE = "Não encontrei esse código. Confira o texto na tela e envie de novo, sem alterar os números."
    REUTILIZADO = "Esse código já foi usado. Se já confirmou, entre no portal. Se não, gere outro na tela."
    SENHA_OK = "Código recebido. Volte à tela e escolha a nova senha."
    LIMITE_MSG = "Muitas mensagens. Espere alguns minutos e tente de novo."

    def self.tratar(wa_id:, texto:)
      extraido = Responsaveis::Codigo.extrair(texto)
      return if extraido.blank?

      tipo, frase = extraido
      if numero_bloqueado?(wa_id)
        return responder(wa_id, LIMITE_MSG)
      end

      resposta = tipo == :senha ? senha(wa_id, frase) : cadastro(wa_id, frase)
      responder(wa_id, resposta)
    end

    def self.cadastro(wa_id, frase)
      convite = achar_convite(frase, wa_id)
      return INEXISTENTE if convite.blank?
      return REUTILIZADO if convite.used_at.present?
      return EXPIRADO if convite.code_sent_at.blank? || convite.code_sent_at < Responsaveis::Codigo::VALIDADE.ago
      return LIMITE_MSG if convite.code_attempts >= Responsaveis::Codigo::TENTATIVAS

      convite.increment!(:code_attempts)
      return OUTRO_NUMERO unless Lira::Phone.match?(convite.whatsapp, wa_id)

      resultado = Responsaveis::Convite.confirmar_whatsapp(convite)
      resultado[:ok] ? CONFIRMADO : resultado[:erro].presence || INEXISTENTE
    end

    def self.senha(wa_id, frase)
      conta = achar_conta(frase, wa_id)
      return INEXISTENTE if conta.blank?
      return REUTILIZADO if conta.reset_verified_at.present?
      return EXPIRADO if conta.reset_code_sent_at.blank? || conta.reset_code_sent_at < Responsaveis::Codigo::VALIDADE.ago
      return LIMITE_MSG if conta.reset_attempts >= Responsaveis::Codigo::TENTATIVAS

      conta.increment!(:reset_attempts)
      return OUTRO_NUMERO unless Lira::Phone.match?(conta.whatsapp, wa_id)

      conta.update!(reset_verified_at: Time.current)
      SENHA_OK
    end

    def self.achar_convite(frase, wa_id)
      candidatos = GuardianInvitation.where(codigo_texto: frase).order(code_sent_at: :desc).to_a
      candidatos.find { |convite| Lira::Phone.match?(convite.whatsapp, wa_id) } || candidatos.first
    end

    def self.achar_conta(frase, wa_id)
      candidatos = Responsavel.where(reset_codigo_texto: frase).order(reset_code_sent_at: :desc).to_a
      candidatos.find { |conta| Lira::Phone.match?(conta.whatsapp, wa_id) } || candidatos.first
    end

    def self.numero_bloqueado?(wa_id)
      chave = "portal-wa:#{Lira::Phone.e164(wa_id)}"
      vezes = LIMITE.read(chave).to_i
      return true if vezes >= POR_NUMERO

      LIMITE.write(chave, vezes + 1, expires_in: JANELA)
      false
    end

    def self.responder(wa_id, texto)
      Lira::Whatsapp.reply(to: Lira::Phone.e164(wa_id), body: texto)
      texto
    end
  end
end
