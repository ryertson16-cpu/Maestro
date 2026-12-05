module Grades
  class RecadoMediaAnual
    def self.call(classroom:, rows:, statistics:)
      new(classroom: classroom, rows: rows, statistics: statistics).text
    end

    def initialize(classroom:, rows:, statistics:)
      @classroom = classroom
      @rows = Array(rows)
      @statistics = statistics || {}
    end

    def text
      titulo = [ @classroom.name, @classroom.course&.name ].compact_blank.join(" · ")
      recuperacao = @rows.select { |row| row[:situacao] == :recuperacao }
      abertos = @rows.count { |row| row[:situacao] == :em_andamento }
      linhas = [
        "📊 *Média anual* — #{titulo}",
        "",
        "Olá, turma! 👋",
        "Estou enviando o relatório da média anual. Ela reúne os quatro bimestres. Com 6,0 ou mais, aprovado. Abaixo de 6,0, recuperação.",
        "",
        "👥 Alunos: #{@statistics[:students].to_i}",
        "✅ Aprovados: #{@statistics[:approved].to_i}",
        "⚠️ Em recuperação: #{@statistics[:recovery].to_i}",
        "📈 Média da turma: #{numero(@statistics[:average], 2)}"
      ]
      if abertos.positive?
        linhas << "⏳ Ainda sem os quatro bimestres: #{abertos}"
      end
      if recuperacao.any?
        linhas << ""
        linhas << "*Em recuperação:*"
        recuperacao.each do |row|
          linhas << "• #{row[:student].name} — média #{numero(row[:media_anual], 2)}"
        end
      end
      linhas << ""
      linhas << "O PDF traz a nota de cada bimestre. Qualquer dúvida, me chamem."
      linhas.join("\n")
    end

    private

    def numero(valor, casas)
      return "—" unless NumericScore.recorded?(valor)

      format("%0.#{casas}f", valor.to_d).tr(".", ",")
    end
  end
end
