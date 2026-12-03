module Siage
  class OfficialGradeTable
    ESPERADOS = {
      "name" => "ESTUDANTES",
      "unit1_score" => "1ª UNIDADE (NOTA)",
      "unit1_recovery" => "1ª UNIDADE (REC/REP)",
      "unit2_score" => "2ª UNIDADE (NOTA)",
      "unit2_recovery" => "2ª UNIDADE (REC/REP)",
      "unit3_score" => "3ª UNIDADE (NOTA)",
      "unit3_recovery" => "3ª UNIDADE (REC/REP)",
      "global_recovery" => "REC GLOBAL",
      "period_average" => "MÉDIA DO PERÍODO"
    }.freeze

    def self.read(html)
      new(html).read
    end

    def self.screen(html)
      new(html).screen
    end

    def self.resumo(bimester:, componente:, turma:, rows:)
      lista = Array(rows)
      com_media = lista.count { |linha| linha["period_average"].to_s.strip.present? }
      alunos = lista.size
      "#{bimester}º bimestre · #{componente.presence || "componente"} · #{turma.presence || "turma"} · #{alunos} #{alunos == 1 ? "aluno" : "alunos"} · #{com_media} com média"
    end

    def initialize(html)
      @html = html.to_s
      @doc = Nokogiri::HTML(@html)
    end

    def screen
      periodo = periodo_do_topo
      read.merge(
        "bimester" => periodo[:bimester],
        "recuperacao_final" => periodo[:recuperacao_final],
        "filtrada" => filtro_preenchido?
      )
    end

    def read
      tabelas = @doc.css("table")
      tabela = tabelas.find do |item|
        textos = linhas_da(item).flatten.map { |celula| norm(celula[:texto]) }
        textos.any? { |texto| texto.match?(/unidade/) } && textos.any? { |texto| texto.match?(/estudante/) }
      end
      return falha("Não achei a tabela de notas.") if tabela.blank?

      cabecalhos, corpos = separar(linhas_da(tabela))
      lido = interpretar(cabecalhos, corpos)
      return lido.merge("mais" => mais?(lido["rows"].size)) unless lido["ok"] && lido["rows"].empty?

      papeis = classificar(textos_das_colunas(cabecalhos))
      colunas = papeis.values.max.to_i + 1
      corpo = tabelas.find do |item|
        next false if item == tabela

        linhas_da(item).any? { |celulas| celulas.size >= colunas - 1 && celulas.any? { |celula| !celula[:value].nil? || celula[:texto].match?(/\d/) } }
      end
      lido = interpretar(cabecalhos, separar(linhas_da(corpo)).last) if corpo
      lido.merge("mais" => mais?(lido["rows"].size))
    end

    private

    def periodo_do_topo
      texto = @doc.at("body")&.inner_text.to_s.gsub(/\s+/, " ")
      marca = texto[/Per[ií]odo:\s*(Recupera\S*(?:\s+Final)?|\d+\s*º?\s*(?:Per[ií]odo|Bimestre))/i]
      bruto = marca.to_s.sub(/Per[ií]odo:\s*/i, "")
      if norm(bruto).match?(/recuperacao/)
        return { bimester: nil, recuperacao_final: true }
      end

      numero = bruto[/\d+/].to_i
      { bimester: (1..4).cover?(numero) ? numero : nil, recuperacao_final: false }
    end

    def filtro_preenchido?
      @doc.css("label").each do |rotulo|
        next unless norm(rotulo.text) == "estudante"

        campo = input_do_rotulo(rotulo)
        return true if campo && campo["value"].to_s.strip.present?
      end
      @doc.css("input, textarea").any? do |campo|
        rotulo = norm("#{campo["placeholder"]} #{campo["aria-label"]}")
        rotulo == "estudante" && campo["value"].to_s.strip.present?
      end
    end

    def input_do_rotulo(rotulo)
      if rotulo["for"].present?
        encontrado = @doc.at_css(%(##{rotulo["for"]}))
        return encontrado if encontrado
      end

      rotulo.at_css("input, textarea") || irmao_input(rotulo)
    end

    def irmao_input(rotulo)
      no = rotulo.next_element
      4.times do
        return nil unless no
        return no if %w[input textarea].include?(no.name)

        interno = no.at_css("input, textarea")
        return interno if interno && interno.ancestors("table").empty?

        no = no.next_element
      end
      nil
    end

    def falha(mensagem)
      { "ok" => false, "error" => mensagem, "rows" => [] }
    end

    def norm(texto)
      I18n.transliterate(texto.to_s).downcase.gsub(/[^a-z0-9]+/, " ").squeeze(" ").strip
    end

    def papel_de(texto)
      t = norm(texto)
      return if t.blank?
      return "period_average" if t.match?(/media do periodo/)
      return "global_recovery" if t.match?(/rec global/)
      return "name" if t.match?(/estudante|\baluno\b|nome do aluno/) && !t.match?(/unidade/)

      unidade = t[/\b([1-3])\s*(?:a|o)?\s*unidade\b/, 1]
      return if unidade.blank?

      nota = t.rindex("nota") || -1
      rec = t.rindex("rec") || -1
      return "unit#{unidade}_score" if nota >= 0 && nota > rec

      rec >= 0 ? "unit#{unidade}_recovery" : "unit#{unidade}_score"
    end

    def expandir_celula(celula)
      span = [ celula[:colspan].to_i, 1 ].max
      texto = celula[:texto].to_s
      t = norm(texto)
      unidade = t[/\b([1-3])\s*(?:a|o)?\s*unidade/, 1]
      return Array.new(span, texto) unless unidade && t.include?("nota") && t.include?("rec")

      span = [ span, 2 ].max
      titulo = "#{unidade}ª UNIDADE"
      notas = span / 2
      Array.new(notas, "#{titulo} NOTA") + Array.new(span - notas, "#{titulo} REC/REP")
    end

    def textos_das_colunas(linhas)
      ocupado = []
      colunas = []
      linhas.each_with_index do |celulas, linha|
        indice = 0
        celulas.each do |celula|
          rowspan = [ celula[:rowspan].to_i, 1 ].max
          rotulos = expandir_celula(celula)
          indice += 1 while ocupado.dig(linha, indice)
          rotulos.each_with_index do |rotulo, deslocamento|
            coluna = indice + deslocamento
            rowspan.times do |faixa|
              ocupado[linha + faixa] ||= []
              ocupado[linha + faixa][coluna] = true
            end
            colunas[coluna] ||= []
            colunas[coluna][linha] = rotulo if rotulo.present?
          end
          indice += rotulos.size
        end
      end
      colunas.map { |partes| Array(partes).compact_blank.join(" ") }
    end

    def linhas_da(tabela)
      tabela.xpath("./thead/tr | ./tbody/tr | ./tfoot/tr | ./tr").map do |tr|
        tr.xpath("./th | ./td").map { |no| celula_de(no) }
      end
    end

    def parece_aluno?(celulas)
      return true if celulas.any? { |celula| !celula[:value].nil? }

      primeiro = norm(celulas.dig(0, :texto))
      return false if primeiro.blank? || primeiro.match?(/unidade|media do periodo|rec global|nota|rec/)
      return false if primeiro.match?(/\A(estudantes|estudante|aluno|nome do aluno)\z/)

      primeiro.split.size >= 2
    end

    def separar(linhas)
      cabecalhos = []
      corpos = []
      cabecalho = true
      linhas.each do |celulas|
        next if celulas.empty?

        if cabecalho && !parece_aluno?(celulas) && celulas.any? { |celula| norm(celula[:texto]).match?(/estudante|unidade|media|rec/) }
          cabecalhos << celulas
        else
          cabecalho = false
          corpos << celulas
        end
      end
      [ cabecalhos, corpos ]
    end

    def classificar(textos)
      papeis = {}
      textos.each_with_index do |texto, indice|
        papel = papel_de(texto)
        papeis[papel] ||= indice if papel
      end
      completar_pares(textos, papeis)
      (1..3).each do |numero|
        nota = "unit#{numero}_score"
        recuperacao = "unit#{numero}_recovery"
        papeis[recuperacao] = papeis[nota] if papeis[nota] && papeis[recuperacao].nil?
      end
      papeis
    end

    def completar_pares(textos, papeis)
      (1..3).each do |numero|
        nota = "unit#{numero}_score"
        recuperacao = "unit#{numero}_recovery"
        colunas = textos.each_with_index.filter_map do |texto, indice|
          indice if norm(texto).match?(/\b#{numero}\s*(?:a|o)?\s*unidade/)
        end
        next if colunas.size < 2

        papeis[nota] = colunas[0] if papeis[nota].nil? || papeis[nota] == papeis[recuperacao]
        papeis[recuperacao] = colunas[1] if papeis[recuperacao].nil? || papeis[recuperacao] == papeis[nota]
      end
    end

    def interpretar(cabecalhos, corpos)
      textos = textos_das_colunas(cabecalhos)
      papeis = classificar(textos)
      faltando = ESPERADOS.filter_map { |papel, rotulo| rotulo if papeis[papel].nil? }
      if faltando.any?
        lidos = textos.map { |texto| texto.presence || "vazio" }.join(" | ")[0, 400]
        return falha("Não achei o cabeçalho: #{faltando.join(', ')}. Lidos: #{lidos}")
      end

      rows = corpos.filter_map do |celulas|
        linha = celulas.size > textos.size ? ler_com_subcolunas(textos, celulas) : ler_por_indice(papeis, celulas)
        next if linha["name"].blank? || norm(linha["name"]) == "estudantes"

        linha
      end
      { "ok" => true, "rows" => rows }
    end

    def valores_de(celula)
      return Array(celula[:valores]).map { |item| limpar(item) } if celula[:valores]
      return [ limpar(celula[:value]) ] unless celula[:value].nil?

      []
    end

    def recuperacao?(celula)
      t = norm(celula[:texto])
      t.match?(/rec/) && !t.match?(/nota/)
    end

    def ler_por_indice(papeis, celulas)
      ESPERADOS.keys.index_with do |papel|
        unidade = papel[/^unit(\d)_(score|recovery)$/]
        numero = papel[/^unit(\d)_/, 1]
        if numero && papeis["unit#{numero}_score"] == papeis["unit#{numero}_recovery"]
          vals = valores_de(celulas[papeis["unit#{numero}_score"]] || {})
          next unidade.end_with?("score") ? vals[0].to_s : vals[1].to_s
        end

        celula = celulas[papeis[papel]] || { texto: "", value: nil }
        papel == "name" ? limpar(celula[:texto]) : valor(celula)
      end
    end

    def ler_com_subcolunas(textos, celulas)
      linha = ESPERADOS.keys.index_with { "" }
      indice = 0
      textos.each do |texto|
        papel = papel_de(texto)
        next if papel.blank? || indice >= celulas.size

        if papel == "name"
          linha["name"] = limpar(celulas[indice][:texto])
          indice += 1
        elsif papel.end_with?("_score")
          rec = papel.sub("_score", "_recovery")
          atual = celulas[indice]
          proxima = celulas[indice + 1]
          vals = valores_de(atual)
          if vals.size >= 2
            linha[papel] = vals[0].to_s
            linha[rec] = vals[1].to_s
            indice += 1
          elsif proxima && recuperacao?(proxima) && !recuperacao?(atual)
            linha[papel] = vals.any? ? vals[0].to_s : valor(atual)
            linha[rec] = valor(proxima)
            indice += 2
          else
            linha[papel] = vals.any? ? vals[0].to_s : valor(atual)
            indice += 1
          end
        elsif papel.end_with?("_recovery")
          if linha[papel].blank?
            linha[papel] = valor(celulas[indice])
            indice += 1
          end
        else
          linha[papel] = valor(celulas[indice])
          indice += 1
        end
      end
      linha
    end

    def celula_de(no)
      copia = no.dup
      copia.css("svg, img, i, button").remove
      copia.css("[title], [aria-label]").each do |el|
        aviso = "#{el['title']} #{el['aria-label']}"
        el.remove if aviso.match?(/remanejado/i)
      end
      inputs = no.css("input, textarea").reject { |el| %w[hidden checkbox radio].include?(el["type"].to_s.downcase) }
      {
        colspan: no["colspan"],
        rowspan: no["rowspan"],
        texto: texto_da(copia),
        value: inputs.any? ? inputs.first["value"].to_s : nil,
        valores: inputs.any? ? inputs.map { |el| el["value"].to_s } : nil
      }
    end

    def texto_da(no)
      pedacos = no.children.map { |filho| filho.text? ? filho.text : texto_da(filho) }
      limpar(pedacos.join(" "))
    end

    def valor(celula)
      return limpar(celula[:value]) unless celula[:value].nil?

      texto = limpar(celula[:texto])
      return "" if texto.match?(/\A(?:nota|rec\/?\s*rep)\z/i)

      texto.sub(/\A(?:nota|rec\/?\s*rep)\b\s*/i, "")
    end

    def limpar(texto)
      texto.to_s.gsub(/\s+/, " ").strip
    end

    def mais?(lidas)
      marca = @html.match(/(\d+)\s*[-–]\s*(\d+)\s+de\s+(\d+)/i)
      marca.present? && marca[3].to_i > lidas
    end
  end
end