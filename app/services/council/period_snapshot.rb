module Council
  class PeriodSnapshot
    def self.for(professor:, classroom:, student:, bimester:)
      new(professor:, classroom:, student:, bimester:).to_h
    end

    def initialize(professor:, classroom:, student:, bimester:)
      @professor = professor
      @classroom = classroom
      @student = student
      @bimester = bimester
    end

    def to_h
      {
        "bimester" => @bimester,
        "average" => average,
        "frequency" => frequency,
        "pending" => pending_deliveries
      }
    end

    private

    def average
      score = Bimester::ClosingReport.new(
        professor: @professor,
        classroom: @classroom,
        bimester: @bimester
      ).score_for(@student)
      return unless NumericScore.recorded?(score)

      format("%.1f", score)
    end

    def frequency
      enrollment = Enrollment.find_by(
        professor: @professor,
        classroom: @classroom,
        student: @student,
        status: "active"
      )
      return if enrollment.blank?

      start_day, end_day, = Siage.window_for_bimester(@bimester)
      records = AttendanceRecord.where(professor: @professor, enrollment: enrollment)
      records = records.where(attendance_date: start_day..end_day) if start_day && end_day
      Attendance::Frequency.percentage(records)
    end

    def pending_deliveries
      activities = Grades::BimesterScore.activities_for(@classroom, @bimester)
      return if activities.empty?

      activities.count do |activity|
        activity.due_date.present? &&
          activity.due_date <= Date.current &&
          activity.required_delivery_for?(@student) &&
          ActivitySubmission.find_by(professor: @professor, activity: activity, student: @student).blank?
      end
    end
  end
end
