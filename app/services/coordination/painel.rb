module Coordination
  class Painel
    def self.call(professor, on: Date.current)
      key = Schools::Inherit.key(professor.school&.name)
      return vazio(professor, on) if key.blank?

      Rails.cache.fetch("coordenacao/v2/#{key}/#{on.to_date}", expires_in: 1.day) do
        new(professor, key, on.to_date).to_h
      end
    end

    def self.vazio(professor, on)
      {
        "school" => professor.school&.name.to_s,
        "bimester" => Siage.bimester_for_date(on),
        "generated_on" => on.to_date.iso8601,
        "turmas" => []
      }
    end

    def initialize(professor, key, on)
      @professor = professor
      @key = key
      @on = on
    end

    def to_h
      {
        "school" => @professor.school&.name.to_s,
        "bimester" => bimester,
        "generated_on" => @on.iso8601,
        "turmas" => turmas
      }
    end

    private

    def bimester
      @bimester ||= Siage.bimester_for_date(@on)
    end

    def window
      @window ||= begin
        inicio, fim, = Siage.window_for_bimester(bimester)
        if inicio && fim
          inicio..[ fim, @on ].min
        else
          @on.beginning_of_month..@on
        end
      end
    end

    def colleagues
      @colleagues ||= Professor.joins(:school).includes(:school).select do |professor|
        Schools::Inherit.key(professor.school.name) == @key
      end
    end

    def turmas
      groups = colleagues.flat_map { |professor| professor.classrooms.where(active: true).includes(:course).to_a }
                         .group_by { |classroom| [ Schools::Inherit.key(classroom.name), classroom.school_year ] }

      groups.filter_map do |(nome, ano), rooms|
        next if nome.blank?

        alunos = alunos_da_turma(rooms)
        {
          "key" => nome,
          "name" => rooms.first.name,
          "year" => ano,
          "frequency" => frequencia_geral(rooms),
          "disciplines" => rooms.filter_map { |room| room.course&.name }.uniq.sort,
          "students" => alunos,
          "risks" => riscos_de(alunos),
          "late_calls" => chamadas_atrasadas(rooms),
          "siage" => andamento_siage(rooms)
        }
      end.sort_by { |turma| turma["name"] }
    end

    def frequencia_geral(rooms)
      records = AttendanceRecord.joins(:enrollment)
                                .where(enrollments: { classroom_id: rooms.map(&:id), status: "active" }, attendance_date: window)
      Attendance::Frequency.percentage(records)
    end

    def alunos_da_turma(rooms)
      por_pessoa = Hash.new { |hash, key| hash[key] = { "name" => nil, "disciplines" => [] } }
      rooms.each do |room|
        disciplina = room.course&.name.presence || "Disciplina"
        oficiais = Grades::MediaBimestral.da_turma(room, bimester)
        atividades = Grades::BimesterScore.activities_for(room, bimester).to_a
        room.enrollments.where(status: "active").includes(:student).each do |enrollment|
          chave = Siage::NameKey.for(enrollment.student.name)
          next if chave.blank?

          situacao = situacao_de(enrollment, oficiais[enrollment.student_id], atividades)
          pessoa = por_pessoa[chave]
          pessoa["name"] ||= enrollment.student.name
          pessoa["disciplines"] << {
            "name" => disciplina,
            "professor" => room.professor.name,
            "frequency" => situacao[:frequency],
            "average" => situacao[:average]&.to_f,
            "risk" => situacao[:risk]
          }
        end
      end
      por_pessoa.values.sort_by { |pessoa| pessoa["name"].to_s }
    end

    def riscos_de(alunos)
      alunos.filter_map do |aluno|
        em_risco = aluno["disciplines"].select { |item| item["risk"] }
        next if em_risco.size < 2

        { "name" => aluno["name"], "disciplines" => em_risco.map { |item| item["name"] } }
      end
    end

    def situacao_de(enrollment, oficial, atividades)
      records = AttendanceRecord.where(enrollment: enrollment, attendance_date: window)
      percentual = Attendance::Frequency.percentage(records)
      media = if NumericScore.recorded?(oficial&.period_average)
                oficial.period_average
              else
                Grades::BimesterScore.new(student: enrollment.student, activities: atividades).final_score
              end
      {
        frequency: percentual,
        average: media,
        risk: Attendance::Frequency.below_minimum?(percentual) || (NumericScore.recorded?(media) && media.to_d < 6)
      }
    end

    def chamadas_atrasadas(rooms)
      rooms.filter_map do |room|
        aulas = room.professor.lessons.where(classroom: room, lesson_date: window)
        next if aulas.none?

        feitas = AttendanceRecord.where(lesson_id: aulas.select(:id)).distinct.count(:lesson_id)
        falta = aulas.count - feitas
        next unless falta.positive?

        {
          "professor" => room.professor.name,
          "discipline" => room.course&.name,
          "count" => falta
        }
      end
    end

    def andamento_siage(rooms)
      rooms.map do |room|
        resumo = Siage::Ledger.new(professor: room.professor, classroom: room).summary
        {
          "professor" => room.professor.name,
          "discipline" => room.course&.name,
          "pending" => resumo[:pending],
          "failed" => resumo[:failed]
        }
      end.select { |item| item["pending"].positive? || item["failed"].positive? }
    end
  end
end
