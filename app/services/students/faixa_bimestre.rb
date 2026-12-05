module Students
  class FaixaBimestre
    Result = Data.define(
      :bimester,
      :periodos,
      :resultado,
      :nota_recuperacao
    )

    def self.call(professor:, student:, classroom:, enrollment:, pending_counts:, on: Date.current)
      new(professor:, student:, classroom:, enrollment:, pending_counts:, on:).call
    end

    def initialize(professor:, student:, classroom:, enrollment:, pending_counts:, on:)
      @professor = professor
      @student = student
      @classroom = classroom
      @enrollment = enrollment
      @pending_counts = pending_counts
      @on = on.to_date
    end

    def call
      anual = Grades::ResultadoAnual.call(medias)
      Result.new(
        bimester: bimester,
        periodos: periodos,
        resultado: anual[:resultado],
        nota_recuperacao: anual[:nota_recuperacao]
      )
    end

    private

    def bimester
      @bimester ||= Siage.bimester_for_date(@on)
    end

    def medias
      @medias ||= (1..4).map { |numero| media_de(numero) }
    end

    def periodos
      lista = (1..4).map { |numero| periodo(numero) }
      lista << periodo("ano")
      lista
    end

    def periodo(numero)
      chave = numero.to_s
      presenca = Monitoring::BuscaAtiva.presenca(@professor, @enrollment, on: @on, bimester: chave)
      media = chave == "ano" ? media_anual : medias[numero - 1]
      pendentes = chave == "ano" ? @pending_counts.values.sum : @pending_counts[numero].to_i
      {
        "key" => chave,
        "frequency_label" => chave == "ano" ? "Frequência do ano" : "Frequência do #{numero}º bimestre",
        "absence_label" => chave == "ano" ? "Faltas no ano" : "Faltas no bimestre",
        "average_label" => chave == "ano" ? "Média anual" : "Média do período",
        "pending_label" => "Entregas em aberto",
        "percentage" => presenca.percentage,
        "absences" => presenca.absences,
        "streak" => presenca.streak,
        "media" => media&.to_f,
        "pending" => pendentes
      }
    end

    def media_anual
      registradas = medias.select { |nota| NumericScore.recorded?(nota) }
      return if registradas.empty?

      (registradas.sum(&:to_d) / registradas.size).round(2)
    end

    def media_de(numero)
      return unless @classroom

      oficial = Grades::MediaBimestral.da_turma(@classroom, numero)[@student.id]
      atividades = Grades::BimesterScore.activities_for(@classroom, numero)
      recuperacao = RecoveryGrade.find_by(
        professor: @professor,
        classroom: @classroom,
        student: @student,
        bimester: numero
      )
      caderno = Grades::BimesterScore.new(
        student: @student,
        activities: atividades,
        recovery: recuperacao
      ).final_score
      Grades::MediaBimestral.exibida(oficial: oficial, caderno: caderno)
    end
  end
end
