module Bimester
  class ClosingReport
    Item = Data.define(:kind, :severity, :label, :detail, :path)
    Line = Data.define(:key, :label, :count, :detail, :path)

    def initialize(professor:, classroom:, bimester:)
      @professor = professor
      @classroom = classroom
      @bimester = bimester
    end

    def setting
      @setting ||= @classroom.bimester_setting_for(@bimester)
    end

    def items
      @items ||= [
        *missing_grade_items,
        *recovery_items,
        *attendance_items,
        *siage_items,
        *pending_activity_items
      ]
    end

    def lines
      @lines ||= [
        call_line,
        activity_line,
        recovery_line,
        siage_line,
        council_line
      ]
    end

    def blocking?
      lines.any? { |line| line.count.positive? }
    end

    def summary
      {
        danger: items.count { |item| item.severity == :danger },
        warning: items.count { |item| item.severity == :warning },
        closed: setting.closed?
      }
    end

    def score_for(student)
      final_score_for(student)
    end

    def window
      Siage.window_for_bimester(@bimester)
    end

    private

    def call_line
      Line.new(
        :calls,
        "Aulas do calendário sem chamada",
        missing_call_count,
        "Dia letivo com horário e sem chamada nesta turma.",
        "/attendance_records?classroom_id=#{@classroom.id}"
      )
    end

    def activity_line
      Line.new(
        :activities,
        "Atividades sem nota lançada",
        unscored_activity_count,
        "Prazo vencido e ainda falta nota de algum aluno.",
        "/grades?classroom_id=#{@classroom.id}&bimester=#{@bimester}"
      )
    end

    def recovery_line
      Line.new(
        :recovery,
        "REC ainda não aplicada",
        missing_recovery_count,
        "Média abaixo do mínimo e sem nota de recuperação.",
        "/grades?classroom_id=#{@classroom.id}&bimester=#{@bimester}"
      )
    end

    def siage_line
      Line.new(
        :siage,
        "Envios ao SIAGE pendentes ou com falha",
        open_siage_count,
        "Aula deste período ainda não conferida no portal.",
        "/siage/livro?classroom_id=#{@classroom.id}"
      )
    end

    def council_line
      Line.new(
        :council,
        "Pareceres do conselho não gerados",
        missing_council_count,
        "Aluno ativo sem parecer neste bimestre.",
        "/council_notes?classroom_id=#{@classroom.id}"
      )
    end

    def period_range
      start_day, end_day, = window
      return if start_day.blank?

      finish = [ end_day, Date.current ].min
      return if finish < start_day

      start_day..finish
    end

    def missing_call_count
      range = period_range
      return 0 if range.blank?

      entries = TimetableEntry.where(classroom: @classroom).group_by(&:weekday)
      return 0 if entries.empty?

      called = AttendanceRecord
               .joins(:enrollment)
               .where(enrollments: { classroom_id: @classroom.id, professor_id: @professor.id }, attendance_date: range)
               .distinct
               .pluck(:attendance_date)
               .to_set
      blocked = @professor.school_calendar_days.where(day: range).select(&:blocks_lessons?).map(&:day).to_set

      range.sum do |day|
        next 0 if day.on_weekend? || blocked.include?(day)

        slots = entries[day.cwday]
        next 0 if slots.blank? || called.include?(day)

        slots.size
      end
    end

    def unscored_activity_count
      due = activities.select { |activity| activity.due_date.present? && activity.due_date <= Date.current }
      return 0 if due.empty? || students.empty?

      scored = ActivitySubmission
               .where(professor: @professor, activity_id: due.map(&:id))
               .where.not(score: nil)
               .pluck(:activity_id, :student_id)
               .to_set

      due.count do |activity|
        students.any? do |student|
          activity.required_delivery_for?(student) && !scored.include?([ activity.id, student.id ])
        end
      end
    end

    def missing_recovery_count
      minimum = (setting.minimum_score || 6).to_d
      done = RecoveryGrade.where(professor: @professor, classroom: @classroom, bimester: @bimester).pluck(:student_id).to_set

      students.count do |student|
        score = final_score_for(student)
        NumericScore.recorded?(score) && score < minimum && !done.include?(student.id)
      end
    end

    def open_siage_count
      range = period_range
      return 0 if range.blank?

      lesson_ids = @professor.lessons.where(classroom: @classroom, lesson_date: range).pluck(:id).to_set
      Siage::Ledger.new(professor: @professor, classroom: @classroom).rows.count do |row|
        lesson_ids.include?(row.lesson.id) && row.status.in?(%w[pending exported failed])
      end
    end

    def missing_council_count
      return 0 if students.empty?

      noted = CouncilNote.where(professor: @professor, classroom: @classroom, bimester: @bimester).distinct.count(:student_id)
      [ students.size - noted, 0 ].max
    end

    def students
      @students ||= Enrollment
                    .where(professor: @professor, classroom: @classroom, status: "active")
                    .includes(:student)
                    .joins(:student)
                    .order("students.name")
                    .map(&:student)
    end

    def activities
      @activities ||= Grades::BimesterScore.activities_for(@classroom, @bimester).to_a
    end

    def missing_grade_items
      students.filter_map do |student|
        next if student_has_average?(student)

        Item.new(
          :grades,
          :danger,
          student.name,
          "Sem média neste bimestre.",
          "/grades?classroom_id=#{@classroom.id}&bimester=#{@bimester}"
        )
      end
    end

    def recovery_items
      minimum = (setting.minimum_score || 6).to_d
      students.filter_map do |student|
        score = final_score_for(student)
        next unless NumericScore.recorded?(score)
        next unless score < minimum

        Item.new(
          :recovery,
          :warning,
          student.name,
          "Média #{format('%.1f', score)} abaixo de #{format('%.1f', minimum)}.",
          "/grades?classroom_id=#{@classroom.id}&bimester=#{@bimester}"
        )
      end
    end

    def attendance_items
      start_day, end_day, = window
      range = start_day..end_day if start_day && end_day

      students.filter_map do |student|
        enrollment = Enrollment.find_by(professor: @professor, classroom: @classroom, student: student, status: "active")
        next if enrollment.blank?

        records = AttendanceRecord.where(professor: @professor, enrollment: enrollment)
        records = records.where(attendance_date: range) if range
        next if records.empty?

        percentage = Attendance::Frequency.percentage(records)
        next unless Attendance::Frequency.below_minimum?(percentage)

        Item.new(
          :attendance,
          :danger,
          student.name,
          "Frequência #{percentage}% no período.",
          "/attendance_records?classroom_id=#{@classroom.id}"
        )
      end
    end

    def siage_items
      start_day, end_day, = window
      lessons = @professor.lessons.where(classroom: @classroom)
      lessons = lessons.where(lesson_date: start_day..end_day) if start_day && end_day
      ledger = Siage::Ledger.new(professor: @professor, classroom: @classroom)
      pending = ledger.rows.select { |row| row.status == "pending" && lessons.map(&:id).include?(row.lesson.id) }

      pending.map do |row|
        Item.new(
          :siage,
          :warning,
          row.classroom.name,
          "Aula de #{I18n.l(row.lesson.lesson_date)} ainda não conferida no SIAGE.",
          "/siage/livro"
        )
      end
    end

    def pending_activity_items
      due = activities.select { |activity| activity.due_date.present? && activity.due_date <= Date.current }
      return [] if due.empty?

      students.filter_map do |student|
        missing = due.count do |activity|
          activity.required_delivery_for?(student) &&
            ActivitySubmission.find_by(professor: @professor, activity: activity, student: student).blank?
        end
        next unless missing.positive?

        Item.new(
          :activities,
          :warning,
          student.name,
          "#{missing} atividade(s) sem entrega.",
          "/grade_levels?classroom_id=#{@classroom.id}"
        )
      end
    end

    def student_has_average?(student)
      return true if NumericScore.recorded?(oficiais[student.id]&.period_average)

      NumericScore.recorded?(average_for(student))
    end

    def score_calculator(student)
      Grades::BimesterScore.new(
        student: student,
        activities: activities,
        recovery: RecoveryGrade.find_by(
          professor: @professor,
          classroom: @classroom,
          student: student,
          bimester: @bimester
        )
      )
    end

    def average_for(student)
      score_calculator(student).average
    end

    def final_score_for(student)
      Grades::MediaBimestral.exibida(
        oficial: oficiais[student.id],
        caderno: score_calculator(student).final_score
      )
    end

    def oficiais
      @oficiais ||= Grades::MediaBimestral.da_turma(@classroom, @bimester)
    end
  end
end
