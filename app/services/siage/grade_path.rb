module Siage
  class GradePath
    def self.action(html, turma:, componente:)
      new(html).action(turma: turma, componente: componente)
    end

    def self.tab(html)
      new(html).tab
    end

    def self.lupa(html, bimester:)
      new(html).lupa(bimester: bimester)
    end

    def initialize(html)
      @doc = Nokogiri::HTML(html.to_s)
    end

    def action(turma:, componente:)
      linha = linhas.find { |tr| bate_turma?(texto(tr), turma) && bate_componente?(texto(tr), componente) }
      return falha("Não achei a turma #{turma} – #{componente} na lista do SIAGE") if linha.blank?

      botao = botoes(linha).find { |el| acao_segura?(el) }
      return falha("Não achei o botão de ação da turma.") if botao.blank?

      { "ok" => true, "title" => rotulo(botao), "turma" => texto(linha)[/[^\n]+/].to_s.strip }
    end

    def tab
      el = @doc.css("a, button, [role=tab]").find { |item| norm(item.text) == "registro de avaliacoes" }
      return falha("Não achei a aba Registro de Avaliações.") if el.blank?

      { "ok" => true, "title" => el.text.to_s.strip }
    end

    def lupa(bimester:)
      linha = linhas.find do |tr|
        t = norm(tr.text)
        next false if t.include?("recuperacao final")

        t.match?(/\b#{bimester}\s*(?:o|bimestre)\b/)
      end
      return falha("Não achei o #{bimester}º bimestre.") if linha.blank?

      botao = botoes(linha).find { |el| lupa_segura?(el) }
      return falha("Não achei a lupa do #{bimester}º bimestre.") if botao.blank?

      { "ok" => true, "title" => rotulo(botao), "periodo" => texto(linha).gsub(/\s+/, " ").strip }
    end

    private

    def linhas
      @doc.css("tr")
    end

    def botoes(linha)
      linha.css("button, a")
    end

    def falha(mensagem)
      { "ok" => false, "error" => mensagem }
    end

    def norm(texto)
      NameKey.for(texto)
    end

    def texto(el)
      el.text.to_s
    end

    def rotulo(el)
      [ el["title"], el["aria-label"], el["class"], el.text ].compact.join(" ")
    end

    def acao_segura?(el)
      t = norm(rotulo(el))
      return false if t.match?(/editar|pencil|salvar|lancar/)

      t.match?(/visualizar|prancheta|clipboard|acao/) || t.blank? || el["title"].to_s.match?(/visualizar/i)
    end

    def lupa_segura?(el)
      t = norm(rotulo(el))
      return false if t.match?(/editar|pencil|lock|salvar|lancar/)

      t.match?(/visualizar|lupa|search|pi eye|pi search/)
    end

    def bate_turma?(texto, turma)
      Siage::GradeFetch.mesma_turma?(NameKey.for(turma), NameKey.for(texto))
    end

    def bate_componente?(texto, componente)
      chave = norm(componente)
      return true if chave.blank?

      norm(texto).include?(chave)
    end
  end
end