module Portal
  class ResumoSemanal
    def self.deliver!(on: Date.current)
      day = on.to_date
      return unless day.monday?

      Responsavel.where(email_resumo: true).where.not(email: [ nil, "" ]).find_each do |responsavel|
        next if responsavel.resumo_sent_on == day

        texto = texto_para(responsavel, on: day)
        ResponsavelMailer.with(email: responsavel.email, nome: responsavel.nome, texto: texto).resumo.deliver_now
        responsavel.update_column(:resumo_sent_on, day)
      end
    end

    def self.texto_para(responsavel, on: Date.current)
      inicio = on.to_date - 7.days
      fim = on.to_date - 1.day
      blocos = responsavel.filhos_visiveis.map { |conta| bloco(conta, inicio, fim) }
      corpo = blocos.compact_blank.join("\n\n")
      corpo.presence || "Nada novo na semana de #{I18n.l(inicio)} a #{I18n.l(fim)}."
    end

    def self.bloco(conta, inicio, fim)
      students = conta.students.to_a
      return if students.empty?

      linhas = [ conta.full_name ]
      faltas = faltas_de(students, inicio, fim)
      linhas << (faltas.empty? ? "Faltas: nenhuma." : "Faltas: #{faltas.join('; ')}.")
      entregas = entregas_de(students, inicio, fim)
      linhas << (entregas.empty? ? "Entregas: nenhuma com prazo nesta semana." : "Entregas: #{entregas.join('; ')}.")
      notas = notas_de(students, inicio, fim)
      linhas << (notas.empty? ? "Notas novas: nenhuma." : "Notas novas: #{notas.join('; ')}.")
      linhas.join("\n")
    end

    def self.faltas_de(students, inicio, fim)
      AttendanceRecord
        .joins(:enrollment)
        .where(enrollments: { student_id: students.map(&:id) }, status: "absent", attendance_date: inicio..fim)
        .includes(enrollment: [ :student, :classroom ])
        .map { |record| "#{record.enrollment.student.name} em #{I18n.l(record.attendance_date)} (#{record.enrollment.classroom.name})" }
    end

    def self.entregas_de(students, inicio, fim)
      classroom_ids = Enrollment.where(student_id: students.map(&:id), status: "active").distinct.pluck(:classroom_id)
      Activity.joins(:lesson).where(lessons: { classroom_id: classroom_ids }, due_date: inicio..fim).includes(:lesson, :activity_submissions).flat_map do |activity|
        students.filter_map do |student|
          next unless activity.required_delivery_for?(student)

          entrega = activity.activity_submissions.find { |item| item.student_id == student.id }
          estado = entrega.present? ? "entregue" : "em aberto"
          "#{student.name}: #{activity.title} (#{estado})"
        end
      end
    end

    def self.notas_de(students, inicio, fim)
      periodo = inicio.beginning_of_day..fim.end_of_day
      linhas = ActivitySubmission
               .where(student_id: students.map(&:id), updated_at: periodo)
               .where.not(score: nil)
               .includes(:activity, :student)
               .map { |item| "#{item.student.name}: #{item.activity.title} #{item.score}" }
      oficiais = OfficialGrade
                 .where(student_id: students.map(&:id), imported_at: periodo)
                 .includes(:student)
                 .map { |nota| "#{nota.student.name}: oficial #{nota.period_average}" }
      linhas + oficiais
    end
  end
end
