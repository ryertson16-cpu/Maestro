module Students
  class ProvaFinal
    Linha = Data.define(:classroom, :necessaria, :prova, :situacao)

    def self.linhas(professor:, student:, enrollments:)
      salas = Array(enrollments).filter_map(&:classroom).uniq
      return [] if salas.empty?

      provas = FinalExamScore.where(student: student, classroom_id: salas.map(&:id)).index_by(&:classroom_id)
      salas.filter_map do |sala|
        anual = Grades::ResultadoAnual.call(medias(professor, student, sala))
        next unless anual[:resultado].in?(%i[recuperacao reprovado])

        prova = provas[sala.id]&.score
        necessaria = anual[:nota_recuperacao]
        Linha.new(
          classroom: sala,
          necessaria: necessaria,
          prova: prova,
          situacao: situacao(necessaria: necessaria, prova: prova)
        )
      end
    end

    def self.situacao(necessaria:, prova:)
      return :reprovado if necessaria.nil?
      return nil unless NumericScore.recorded?(prova)

      prova.to_d >= necessaria.to_d ? :aprovado : :reprovado
    end

    def self.medias(professor, student, classroom)
      (1..4).map do |numero|
        oficial = Grades::MediaBimestral.da_turma(classroom, numero)[student.id]
        atividades = Grades::BimesterScore.activities_for(classroom, numero)
        recuperacao = RecoveryGrade.find_by(
          professor: professor,
          classroom: classroom,
          student: student,
          bimester: numero
        )
        caderno = Grades::BimesterScore.new(
          student: student,
          activities: atividades,
          recovery: recuperacao
        ).final_score
        Grades::MediaBimestral.exibida(oficial: oficial, caderno: caderno)
      end
    end
  end
end