module Grades
  class MediaBimestral
    def self.da_turma(classroom, bimester)
      notas = OfficialGrade.where(classroom_id: classroom.id, bimester: bimester).to_a
      notas.group_by(&:student_id).transform_values { |lista| escolher(lista, classroom) }.compact
    end

    def self.escolher(notas, classroom)
      lista = Array(notas)
      chave = OfficialGrade.chave(classroom.nome_da_disciplina)
      lista.find { |nota| nota.disciplina_key == chave } || (lista.one? ? lista.first : nil)
    end

    def self.exibida(oficial:, caderno:)
      NumericScore.recorded?(oficial&.period_average) ? oficial.period_average : caderno
    end

    def self.diverge?(oficial:, caderno:)
      return false unless NumericScore.recorded?(oficial&.period_average) && NumericScore.recorded?(caderno)

      oficial.period_average.to_d != caderno.to_d
    end
  end
end
