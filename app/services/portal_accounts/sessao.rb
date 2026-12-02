module PortalAccounts
  class Sessao
    INATIVIDADE = 2.hours
    DURACAO_MAXIMA = 12.hours

    def self.registrar!(session, conta, id_key:)
      agora = Time.current.to_i
      session[id_key] = conta.id
      session[chave_versao(id_key)] = conta.session_version.to_i
      session[chave_inicio(id_key)] = agora
      session[chave_visto(id_key)] = agora
    end

    def self.aceita?(session, conta, id_key:)
      return false if conta.blank?
      return false if session[chave_versao(id_key)].to_i != conta.session_version.to_i

      !expirada?(session, id_key:)
    end

    def self.expirada?(session, id_key:)
      agora = Time.current.to_i
      inicio = session[chave_inicio(id_key)].to_i
      visto = session[chave_visto(id_key)].to_i
      return true if inicio.zero? || visto.zero?
      return true if agora - visto > INATIVIDADE
      return true if agora - inicio > DURACAO_MAXIMA

      false
    end

    def self.tocar!(session, id_key:)
      session[chave_visto(id_key)] = Time.current.to_i
    end

    def self.limpar!(session, id_key:)
      session.delete(id_key)
      session.delete(chave_versao(id_key))
      session.delete(chave_inicio(id_key))
      session.delete(chave_visto(id_key))
    end

    def self.invalidar_contas!(ids)
      lista = Array(ids).compact
      return if lista.empty?

      PortalAccount.where(id: lista).update_all("session_version = session_version + 1")
    end

    def self.chave_versao(id_key)
      :"#{id_key}_version"
    end

    def self.chave_inicio(id_key)
      :"#{id_key}_iniciada_em"
    end

    def self.chave_visto(id_key)
      :"#{id_key}_visto_em"
    end
  end
end
