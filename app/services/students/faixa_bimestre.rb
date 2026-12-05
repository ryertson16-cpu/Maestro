module Students
  class FaixaBimestre
    Result = Data.define(
      :bimester,
      :percentage,
      :absences,
      :streak,
      :media,
      :resultado,
      :nota_recuperacao,
      :pending_count
    )

    def self.call(professor:, student:, classroom:, enrollment:, pending_count:, on: Date.current)
      new(professor:, student:, classroom:, enrollment:, pending_count:, on:).call
    end

    def initialize(professor:, student:, classroom:, enrollment:, pending_count:, on:)
      @professor = professor
      @student = student
      @classroom = classroom
      @enrollment = enrollment
      @pending_count = pending_count
      @on = on.to_date
    end

    def call
      presenca = Monitoring::BuscaAtiva.presenca(@professor, @enrollment, on: @on)
      anual = Grades::ResultadoAnual.call(medias)
      Result.new(
        bimester: bimester,
        percentage: presenca.percentage,
        absences: presenca.absences,
        streak: presenca.streak,
        media: medias[bimester - 1],
        resultado: anual[:resultado],
        nota_recuperacao: anual[:nota_recuperacao],
        pending_count: @pending_count
      )
    end

    private

    def bimester
      @bimester ||= Siage.bimester_for_date(@on)
    end

    def medias
      @medias ||= (1..4).map { |numero| media_de(numero) }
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
