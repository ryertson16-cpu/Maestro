module PortalAluno
  class Resumo
    AVALIACOES = [ "Prova", "Atividade avaliativa", "Simulado ENEM" ].freeze

    def self.call(conta)
      new(conta).to_h
    end

    def initialize(conta)
      @conta = conta
    end

    def to_h
      {
        frequencias: frequencias,
        notas: notas,
        a_fazer: classificadas[:fazer],
        atrasadas: classificadas[:atrasada],
        aguardando: classificadas[:aguardando],
        nao_realizadas: classificadas[:nao_realizada],
        entregues: classificadas[:entregue],
        calendario: calendario
      }
    end

    private

    def matriculas
      @matriculas ||= Enrollment.where(student_id: @conta.students.select(:id), status: "active")
                                .joins(:classroom)
                                .where(classrooms: { portal_ativo: true })
                                .includes(
                                  :attendance_records,
                                  :student,
                                  professor: :school,
                                  classroom: [ :course, :bimester_settings, { school_course: :courses } ]
                                )
                                .order("classrooms.name")
                                .to_a
    end

    def frequencias
      matriculas.map do |matricula|
        registros = matricula.attendance_records.to_a
        foto = Attendance::Frequency.snapshot(registros)
        faltas = foto[:total].zero? ? nil : (foto[:absent].to_f / foto[:total] * 100).round(1)

        {
          matricula: matricula,
          foto: foto,
          faltas: faltas,
          alerta: alerta_de_falta(faltas),
          recentes: registros.select { |registro| registro.absent? || registro.late? }
                             .sort_by(&:attendance_date)
                             .reverse
                             .first(5)
        }
      end
    end

    def alerta_de_falta(faltas)
      return if faltas.nil?
      return "vermelho" if faltas >= 25
      return "amarelo" if faltas >= 20

      nil
    end

    def notas
      matriculas.map do |matricula|
        bimestres = (1..4).map do |numero|
          atividades = Grades::BimesterScore.activities_for(matricula.classroom, numero)
          recuperacao = RecoveryGrade.find_by(
            student_id: matricula.student_id,
            classroom_id: matricula.classroom_id,
            bimester: numero
          )
          calculo = Grades::BimesterScore.new(
            student: matricula.student,
            activities: atividades,
            recovery: recuperacao
          )
          minimo = matricula.classroom.bimester_settings.find { |item| item.bimester == numero }&.minimum_score || 6
          final = calculo.final_score

          {
            numero: numero,
            media: calculo.average,
            recuperacao: recuperacao&.score,
            final: final,
            minimo: minimo.to_d,
            abaixo: NumericScore.recorded?(final) && final < minimo.to_d
          }
        end

        { matricula: matricula, bimestres: bimestres }
      end
    end

    def classificadas
      @classificadas ||= begin
        grupos = { fazer: [], atrasada: [], aguardando: [], nao_realizada: [], entregue: [] }
        atividades_visiveis.each do |atividade|
          matricula = matricula_da(atividade)
          next if matricula.blank?
          next unless atividade.required_delivery_for?(matricula.student)

          entrega = entrega_de(atividade, matricula.student)
          grupos[faixa(atividade, entrega)] << { atividade: atividade, entrega: entrega, matricula: matricula }
        end
        grupos[:fazer].sort_by! { |item| item[:atividade].due_date }
        grupos[:atrasada].sort_by! { |item| item[:atividade].due_date }
        grupos[:aguardando].sort_by! { |item| item[:atividade].due_date }
        grupos[:nao_realizada].sort_by! { |item| item[:atividade].due_date }
        grupos[:entregue].sort_by! { |item| item[:entrega]&.submitted_on || item[:atividade].due_date }.reverse!
        grupos
      end
    end

    def calendario
      limite = Date.current + 30
      classificadas.values.flatten.select do |item|
        prazo = item[:atividade].due_date
        prazo.present? && prazo >= Date.current && prazo <= limite
      end.sort_by { |item| [ item[:atividade].due_date, item[:atividade].title ] }
    end

    def atividades_visiveis
      return [] if matriculas.empty?

      @atividades_visiveis ||= Activity.joins(:lesson)
                                       .where(lessons: { classroom_id: matriculas.map(&:classroom_id) }, visible_to_students: true)
                                       .includes(
                                         :activity_submissions,
                                         :activity_recipients,
                                         :lesson,
                                         adapted_versions: %i[activity_recipients activity_submissions]
                                       )
                                       .order(:due_date, :title)
                                       .to_a
    end

    def matricula_da(atividade)
      matriculas.find { |matricula| matricula.classroom_id == atividade.lesson.classroom_id }
    end

    def entrega_de(atividade, aluno)
      atividade.activity_submissions.find { |entrega| entrega.student_id == aluno.id }
    end

    def faixa(atividade, entrega)
      return :entregue if NumericScore.recorded?(entrega&.score)
      return :nao_realizada if avaliacao?(atividade) && entrega&.missed_exam?
      return :aguardando if avaliacao?(atividade) && atividade.due_date < Date.current
      return :atrasada if atividade.due_date < Date.current

      :fazer
    end

    def avaliacao?(atividade)
      AVALIACOES.include?(atividade.activity_type)
    end
  end
end
