module Lira
  class Actions
    Result = Data.define(:action, :message)

    def self.propose(professor, text)
      new(professor).propose(text)
    end

    def self.confirm!(action)
      new(action.professor).confirm!(action)
    end

    def initialize(professor)
      @professor = professor
      @toolkit = Toolkit.new(professor)
    end

    def propose(text)
      parsed = parse(Lessons::NameMatcher.normalize(text))
      return if parsed.nil?
      return Result.new(nil, parsed[:message]) if parsed[:message]

      action = @professor.pending_actions.create!(
        tool: parsed[:tool],
        payload: parsed[:payload],
        summary: parsed[:summary],
        status: "pending"
      )
      Result.new(action, "#{action.summary}\nNada foi alterado. Confirme para executar.")
    end

    def confirm!(action)
      return "Esta ação já foi resolvida." unless action.pending?

      message = execute(action)
      action.update!(status: "confirmed", confirmed_at: Time.current)
      AccessLog.record!(
        professor: @professor,
        action: "confirmou_acao",
        subject: action,
        details: { "ferramenta" => action.tool, "resumo" => action.summary }
      )
      message
    end

    private

    def parse(text)
      return aulas_de_hoje if text.match?(/criar (as )?aulas de hoje/)
      return marcar_falta(text) if text.match?(/marcar falta de .+ no \d+/)
      return reenviar(text) if text.match?(/reenviar as falhas da /)
      return lancar(text) if text.match?(/lancar entrega da .+ para /)

      nil
    end

    def aulas_de_hoje
      {
        tool: "criar_aulas",
        payload: { "date" => Date.current.iso8601 },
        summary: "Criar as aulas de hoje (#{I18n.l(Date.current)}) a partir do horário."
      }
    end

    def marcar_falta(text)
      match = text.match(/marcar falta de (.+?) no (\d+)/)
      slot = "#{match[2]}º tempo"
      student = @toolkit.find_student(match[1])
      return { message: "Encontrei mais de um aluno com esse nome. Repita com o nome completo e a turma." } if student.blank? && @toolkit.matching_students(match[1]).size > 1
      return { message: "Não encontrei esse aluno." } if student.blank?

      enrollment = student.enrollments.find { |item| item.status == "active" && item.professor_id == @professor.id }
      return { message: "#{student.name} não está em uma turma ativa." } if enrollment.blank?

      {
        tool: "marcar_falta",
        payload: {
          "student_id" => student.id,
          "classroom_id" => enrollment.classroom_id,
          "date" => Date.current.iso8601,
          "time_slot" => slot
        },
        summary: "Marcar falta de #{student.name} em #{enrollment.classroom.name}, #{slot}, #{I18n.l(Date.current)}."
      }
    end

    def reenviar(text)
      nome = text.sub("reenviar as falhas da ", "").strip
      classroom = @toolkit.find_classroom(nome)
      return { message: "Não encontrei essa turma." } if classroom.blank?

      {
        tool: "reenviar_falhas",
        payload: { "classroom_id" => classroom.id },
        summary: "Reenviar as falhas do SIAGE da turma #{classroom.name}."
      }
    end

    def lancar(text)
      match = text.match(/lancar entrega da (.+?) para (.+)\z/)
      activity = find_activity(match[1])
      return { message: "Não encontrei essa atividade." } if activity.blank?

      destino = match[2].strip
      return { message: "Diga o nome dos alunos ou a turma." } if destino.match?(/\A(estes|essas|os|as) alunos?\z/)

      classroom = @toolkit.find_classroom(destino)
      students = if classroom
        Enrollment.where(professor: @professor, classroom: classroom, status: "active").includes(:student).map(&:student)
      else
        found = @toolkit.matching_students(destino)
        return { message: "Encontrei mais de um aluno. Use o nome completo." } if found.size > 1
        return { message: "Não encontrei o aluno nem a turma." } if found.empty?

        found
      end
      students.select! { |student| activity.required_delivery_for?(student) }
      return { message: "Nenhum desses alunos precisa entregar essa atividade." } if students.empty?

      {
        tool: "lancar_entrega",
        payload: { "activity_id" => activity.id, "student_ids" => students.map(&:id) },
        summary: "Lançar a entrega de #{activity.title} para #{students.map(&:name).to_sentence}."
      }
    end

    def find_activity(title)
      alvo = Lessons::NameMatcher.normalize(title)
      lista = Activity.joins(:lesson).where(lessons: { professor_id: @professor.id }).to_a
      lista.find { |activity| Lessons::NameMatcher.normalize(activity.title) == alvo } ||
        lista.find { |activity| Lessons::NameMatcher.normalize(activity.title).include?(alvo) }
    end

    def execute(action)
      payload = action.payload.to_h
      case action.tool
      when "criar_aulas"
        day = Lessons::DayLessonsFromTimetable.new(
          professor: @professor,
          lesson_date: Date.parse(payload["date"])
        ).call
        day[:ok] ? day[:message].presence || "Aulas de hoje criadas." : day[:error]
      when "marcar_falta"
        classroom = @professor.classrooms.find(payload["classroom_id"])
        Attendance::CallSync.call(
          professor: @professor,
          classroom: classroom,
          date: Date.parse(payload["date"]),
          time_slot: payload["time_slot"],
          entries: [ { enrollment_id: enrollment_id(payload), status: "absent" } ]
        )
        "Falta marcada."
      when "reenviar_falhas"
        count = Siage::RetryFailed.new(@professor).call(classroom_id: payload["classroom_id"])
        count.positive? ? "#{count} falhas voltaram para a fila." : "Não havia falha para reenviar."
      when "lancar_entrega"
        lancar_entrega(payload)
      end
    end

    def enrollment_id(payload)
      Enrollment.find_by!(
        professor: @professor,
        student_id: payload["student_id"],
        classroom_id: payload["classroom_id"],
        status: "active"
      ).id
    end

    def lancar_entrega(payload)
      activity = Activity.joins(:lesson).find_by!(id: payload["activity_id"], lessons: { professor_id: @professor.id })
      count = 0
      Array(payload["student_ids"]).each do |student_id|
        student = @professor.students.find(student_id)
        next unless activity.required_delivery_for?(student)

        record = activity.activity_submissions.find_or_initialize_by(student: student)
        record.professor = @professor
        record.submitted_on = Date.current
        record.save!
        count += 1
      end
      "Entrega lançada para #{count} #{count == 1 ? "aluno" : "alunos"}."
    end
  end
end
