module Monitoring
  class BuscaAtiva
    STREAK = 3
    Entry = Data.define(
      :student, :classroom, :streak, :percentage, :reasons, :history, :message, :last_contact
    )

    Presenca = Data.define(:percentage, :absences, :streak)

    def self.call(professor, classroom: nil, on: Date.current)
      new(professor, classroom:, on:).call
    end

    def self.presenca(professor, enrollment, on: Date.current, bimester: nil)
      new(professor, classroom: enrollment&.classroom, on:).presenca_de(enrollment, bimester:)
    end

    def self.recados_para(portal_account)
      return [] if portal_account.blank?

      portal_account.students.filter_map do |student|
        entry = call(student.professor, on: Date.current).find { |item| item.student.id == student.id }
        next if entry.blank?

        { student: student, message: entry.message }
      end
    end

    def initialize(professor, classroom:, on:)
      @professor = professor
      @classroom = classroom
      @on = on.to_date
    end

    def call
      days = school_days
      return [] if days.empty?

      records = AttendanceRecord
                .where(professor: @professor, attendance_date: days.min..days.max)
                .includes(enrollment: [ :student, :classroom ])
                .select { |record| record.enrollment&.status == "active" }
      records.select! { |record| record.enrollment.classroom_id == @classroom.id } if @classroom

      grouped = records.group_by(&:enrollment_id)
      called = records.group_by { |record| record.enrollment.classroom_id }
                      .transform_values { |list| list.map(&:attendance_date).uniq }
      contacts = latest_contacts(grouped.values.flatten.map { |record| record.enrollment.student_id }.uniq)

      grouped.filter_map do |_enrollment_id, list|
        enrollment = list.first.enrollment
        school_called = called.fetch(enrollment.classroom_id, []).select { |date| days.include?(date) }.sort
        by_date = list.group_by(&:attendance_date)
        streak = streak_for(school_called, by_date)
        percentage = Attendance::Frequency.percentage(list)
        reasons = []
        reasons << "#{streak} faltas seguidas em dias letivos" if streak >= STREAK
        reasons << "Frequência em #{percentage}%" if Attendance::Frequency.below_minimum?(percentage)
        next if reasons.empty?

        Entry.new(
          student: enrollment.student,
          classroom: enrollment.classroom,
          streak: streak,
          percentage: percentage,
          reasons: reasons,
          history: history_for(school_called, by_date),
          message: message_for(enrollment, streak, percentage),
          last_contact: contacts[enrollment.student_id]
        )
      end.sort_by { |entry| [ -entry.streak, entry.student.name ] }
    end

    def presenca_de(enrollment, bimester: nil)
      vazia = Presenca.new(percentage: nil, absences: 0, streak: 0)
      return vazia if enrollment.blank?

      days = days_for(bimester || Siage.bimester_for_date(@on))
      return vazia if days.empty?

      list = AttendanceRecord.where(
        professor: @professor,
        enrollment: enrollment,
        attendance_date: days.min..days.max
      ).to_a
      called = AttendanceRecord.joins(:enrollment)
                               .where(professor: @professor, attendance_date: days.min..days.max)
                               .where(enrollments: { classroom_id: enrollment.classroom_id })
                               .distinct
                               .pluck(:attendance_date)
      school_called = called.select { |date| days.include?(date) }.sort
      by_date = list.group_by(&:attendance_date)
      Presenca.new(
        percentage: Attendance::Frequency.percentage(list),
        absences: list.count(&:absent?),
        streak: streak_for(school_called, by_date)
      )
    end

    private

    def school_days
      days_for(Siage.bimester_for_date(@on))
    end

    def days_for(bimester)
      atual = Siage.bimester_for_date(@on)
      range = if bimester.to_s == "ano"
                inicio = Siage.window_for_bimester(1)&.first || @on.beginning_of_year
                fim = Siage.window_for_bimester(4)&.second || @on
                inicio..[ fim, @on ].min
              else
                numero = bimester.to_i
                numero = atual if numero < 1 || numero > 4
                window = Siage.window_for_bimester(numero)
                if window
                  fim = numero == atual ? [ window[1], @on ].min : window[1]
                  window[0]..fim
                else
                  @on.beginning_of_month..@on
                end
              end
      return [] if range.begin > range.end

      marks = @professor.school_calendar_days.where(day: range)
      view = SchoolCalendar::YearView.new(year: @on.year, marked_days: marks)
      range.select { |date| view.school_day?(date) }
    end

    def streak_for(dates, by_date)
      streak = 0
      dates.reverse_each do |date|
        list = by_date[date]
        break if list.blank?
        break unless list.all?(&:absent?)

        streak += 1
      end
      streak
    end

    def history_for(dates, by_date)
      dates.reverse.filter_map do |date|
        list = by_date[date]
        next if list.blank?

        "#{date.strftime("%d/%m")} #{letter(list)}"
      end.first(6)
    end

    def letter(list)
      return "F" if list.all?(&:absent?)
      return "J" if list.all?(&:justified?)
      return "A" if list.all?(&:late?)

      "P"
    end

    def message_for(enrollment, streak, percentage)
      partes = []
      partes << "#{enrollment.student.name} faltou #{streak} dias letivos seguidos" if streak >= STREAK
      partes << "a frequência neste bimestre está em #{percentage}%" if Attendance::Frequency.below_minimum?(percentage)
      "Olá. #{partes.join(' e ')}. Podemos conversar sobre a presença em #{enrollment.classroom.name}?"
    end

    def latest_contacts(student_ids)
      return {} if student_ids.empty?

      OutreachContact
        .where(professor: @professor, student_id: student_ids)
        .order(contacted_at: :desc)
        .each_with_object({}) { |contact, map| map[contact.student_id] ||= contact }
    end
  end
end
