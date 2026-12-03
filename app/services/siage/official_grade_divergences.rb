module Siage
  class OfficialGradeDivergences
    def initialize(professor:)
      @professor = professor
    end

    def call
      OfficialGrade.joins(:classroom).where(classrooms: { professor_id: @professor.id }).includes(:student, :classroom).filter_map do |nota|
        calculo = Grades::BimesterScore.new(
          student: nota.student,
          activities: Grades::BimesterScore.activities_for(nota.classroom, nota.bimester),
          recovery: RecoveryGrade.find_by(student_id: nota.student_id, classroom_id: nota.classroom_id, bimester: nota.bimester)
        ).final_score
        next unless NumericScore.recorded?(nota.period_average) && NumericScore.recorded?(calculo)
        next if nota.period_average.to_d == calculo.to_d

        {
          classroom: nota.classroom,
          student: nota.student,
          disciplina: nota.disciplina,
          bimester: nota.bimester,
          oficial: nota.period_average,
          caderno: calculo
        }
      end.group_by { |item| item[:classroom] }
    end
  end
end