module PortalAccounts
  module Nome
    PARTICULAS = %w[junior filho neto sobrinho].freeze
    LIGACOES = %w[da de do das dos e].freeze

    module_function

    def login(nome)
      Siage::NameKey.for(nome)
    end

    def school_key(nome)
      I18n.transliterate(nome.to_s).downcase.squish
    end

    def chave_turma(turma)
      "#{login(turma.name)}:#{turma.school_year}"
    end

    def senha_inicial(nome)
      tokens = login(nome).split
      tokens.pop while tokens.size > 1 && PARTICULAS.include?(tokens.last)
      tokens.last.presence || "aluno"
    end

    def parecido?(esquerda, direita)
      esquerda = login(esquerda)
      direita = login(direita)
      return false if esquerda.blank? || direita.blank? || esquerda == direita

      a = tokens_de_pessoa(esquerda)
      b = tokens_de_pessoa(direita)
      return false if a.empty? || b.empty?
      return true if prefixo_de_tokens?(a, b) || prefixo_de_tokens?(b, a)

      (a & b).any?
    end

    def tokens_de_pessoa(nome_normalizado)
      nome_normalizado.split.reject { |token| LIGACOES.include?(token) }
    end

    def prefixo_de_tokens?(menor, maior)
      menor.size < maior.size && maior.first(menor.size) == menor
    end
  end
end
