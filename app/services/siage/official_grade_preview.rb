module Siage
  class OfficialGradePreview
    def initialize(professor:, payload:)
      @professor = professor
      @payload = payload.is_a?(Hash) ? payload.deep_stringify_keys : {}
    end

    def as_json(*)
      return erro("Escolha o bimestre.") unless (1..4).cover?(bimestre)
      return erro(vinculo_erro) if vinculo.blank?

      linhas = rows.map.with_index { |row, indice| classificar(row, indice) }
      completar_nao_reconhecidos(linhas)
      {
        "ok" => true,
        "bimester" => bimestre,
        "disciplina" => disciplina,
        "classroom_id" => vinculo.classroom_id,
        "classroom_name" => vinculo.classroom.name,
        "course_id" => vinculo.course_id,
        "siage_turma_id" => turma_id,
        "titulo" => "Importando #{bimestre}º bimestre — #{disciplina} — #{vinculo.classroom.name}",
        "linhas" => linhas,
        "empty" => linhas.empty?
      }
    end

    private

    def erro(mensagem)
      { "ok" => false, "error" => mensagem, "empty" => true, "linhas" => [] }
    end

    def bimestre
      @payload["bimester"].to_i
    end

    def turma_id
      @payload["siage_turma_id"].to_s.strip
    end

    def componente
      @payload["componente"].to_s.strip
    end

    def rows
      Array(@payload["rows"])
    end

    def vinculo
      return @vinculo if defined?(@vinculo)

      lista = @professor.siage_classroom_bindings.where(siage_turma_id: turma_id).includes(:classroom, :course).to_a
      @vinculo = if lista.empty?
        @vinculo_erro = "Não achei a turma #{turma_id.presence || "(sem código)"} no vínculo com o SIAGE."
        nil
      elsif lista.one?
        lista.first
      else
        chave = NameKey.for(componente)
        achado = lista.find { |item| NameKey.for(item.componente) == chave || NameKey.for(item.course&.name) == chave }
        @vinculo_erro = "O componente #{componente.presence || "(vazio)"} não bate com as disciplinas dessa turma do SIAGE." if achado.blank?
        achado
      end
    end

    def vinculo_erro
      vinculo
      @vinculo_erro.presence || "Não achei a turma no vínculo com o SIAGE."
    end

    def disciplina
      componente.presence || vinculo.course&.name.presence || vinculo.classroom.nome_da_disciplina
    end

    def matriculas
      @matriculas ||= Enrollment.where(classroom_id: vinculo.classroom_id, status: "active").includes(:student).to_a
    end

    def classificar(row, indice)
      nome = row["name"].to_s.strip
      valores = valores_de(row)
      exato = matriculas.find { |item| NameKey.for(item.student.name) == NameKey.for(nome) }
      if exato
        return linha(indice, nome, "exato", exato.student, [], valores)
      end

      candidatos = matriculas.select { |item| nome_parecido?(item.student.name, nome) }
      status = candidatos.any? ? "nome_diferente" : "nao_reconhecido"
      linha(indice, nome, status, nil, candidatos.map(&:student), valores)
    end

    def linha(indice, nome, status, aluno, candidatos, valores)
      atual = aluno && OfficialGrade.find_by(
        student_id: aluno.id,
        classroom_id: vinculo.classroom_id,
        disciplina_key: OfficialGrade.chave(disciplina),
        bimester: bimestre
      )
      grupo = if aluno.nil?
        status
      elsif atual.nil?
        "novo"
      elsif iguais?(atual, valores)
        "igual"
      else
        "alterado"
      end
      caderno = aluno && media_do_caderno(aluno)
      {
        "key" => indice.to_s,
        "siage_name" => nome,
        "grupo" => grupo,
        "student_id" => aluno&.id,
        "student_name" => aluno&.name,
        "candidates" => candidatos.map { |item| candidato_de(item) },
        "values" => serializar(valores),
        "before" => atual ? serializar(atual.valores) : nil,
        "caderno" => caderno&.to_s("F"),
        "diverge" => diverge?(valores[:period_average], caderno)
      }
    end

    def completar_nao_reconhecidos(linhas)
      pareados = linhas.filter_map { |linha| linha["student_id"] }
      livres = matriculas.map(&:student).reject { |aluno| pareados.include?(aluno.id) }
      linhas.each do |linha|
        next unless linha["grupo"] == "nao_reconhecido"

        ordenados = livres.sort_by do |aluno|
          [ comeca_igual?(aluno.name, linha["siage_name"]) ? 0 : 1, aluno.name.to_s.downcase ]
        end
        linha["candidates"] = ordenados.map { |aluno| candidato_de(aluno) }
      end
      linhas
    end

    def candidato_de(aluno)
      media = media_do_caderno(aluno)
      { "id" => aluno.id, "name" => aluno.name, "caderno" => media&.to_s("F") }
    end

    def comeca_igual?(maestro, siage)
      esquerda = tokens(maestro).first
      direita = tokens(siage).first
      return false if esquerda.blank? || direita.blank?

      esquerda.start_with?(direita) || direita.start_with?(esquerda)
    end

    def nome_parecido?(esquerda, direita)
      a = tokens(esquerda)
      b = tokens(direita)
      return false if a.empty? || b.empty? || a == b
      return true if a.first == b.first
      return true if prefixo?(a, b) || prefixo?(b, a)

      (a & b).size >= 2
    end

    def tokens(nome)
      PortalAccounts::Nome.login(nome).split.reject { |token| %w[da de do das dos e].include?(token) }
    end

    def prefixo?(menor, maior)
      menor.size < maior.size && maior.first(menor.size) == menor
    end

    def valores_de(row)
      OfficialGrade::CAMPOS.index_with { |campo| ScoreText.parse(row[campo.to_s]) }
    end

    def iguais?(atual, valores)
      OfficialGrade::CAMPOS.all? { |campo| atual[campo]&.to_d == valores[campo]&.to_d }
    end

    def diverge?(oficial, caderno)
      NumericScore.recorded?(oficial) && NumericScore.recorded?(caderno) && oficial.to_d != caderno.to_d
    end

    def media_do_caderno(aluno)
      atividades = Grades::BimesterScore.activities_for(vinculo.classroom, bimestre)
      recuperacao = RecoveryGrade.find_by(student_id: aluno.id, classroom_id: vinculo.classroom_id, bimester: bimestre)
      Grades::BimesterScore.new(student: aluno, activities: atividades, recovery: recuperacao).final_score
    end

    def serializar(valores)
      valores.to_h { |campo, valor| [ campo.to_s, valor.nil? ? nil : valor.to_d.to_s("F") ] }
    end
  end
end