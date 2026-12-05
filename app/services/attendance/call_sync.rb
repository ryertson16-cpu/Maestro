module Attendance
  class CallSync
    Result = Data.define(:lesson_id, :saved)

    def self.call(professor:, classroom:, date:, time_slot:, entries:)
      new(professor:, classroom:, date:, time_slot:, entries:).call
    end

    def initialize(professor:, classroom:, date:, time_slot:, entries:)
      @professor = professor
      @classroom = classroom
      @date = date.to_date
      @time_slot = time_slot.presence || "1º tempo"
      @entries = Array(entries)
    end

    def call
      lesson = find_or_create_lesson
      saved = 0

      @entries.each do |entry|
        data = entry.to_h.symbolize_keys
        status = data[:status].to_s
        next unless AttendanceRecord.statuses.key?(status)

        enrollment = Enrollment.find_by(
          id: data[:enrollment_id],
          professor: @professor,
          classroom: @classroom,
          status: "active"
        )
        next if enrollment.blank?

        record = AttendanceRecord.find_by(
          professor: @professor,
          enrollment: enrollment,
          attendance_date: @date,
          lesson: lesson
        )
        record ||= AttendanceRecord.find_by(
          professor: @professor,
          enrollment: enrollment,
          attendance_date: @date,
          lesson_id: nil
        )
        record ||= AttendanceRecord.new(
          professor: @professor,
          enrollment: enrollment,
          attendance_date: @date
        )
        record.lesson = lesson
        record.status = status
        record.save!
        saved += 1
      end

      Result.new(lesson_id: lesson.id, saved: saved)
    end

    private

    def find_or_create_lesson
      found = @professor.lessons.find_by(
        classroom: @classroom,
        lesson_date: @date,
        siage_time_slot: @time_slot
      )
      return found if found

      @professor.lessons.create!(
        classroom: @classroom,
        lesson_date: @date,
        siage_time_slot: @time_slot,
        theme: "Chamada de #{@time_slot}"
      )
    end
  end
end
