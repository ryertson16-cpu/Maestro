require "test_helper"

class Attendance::CallSyncTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "chamada-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @student = @professor.students.create!(name: "MARIA GABRIELA")
    @enrollment = Enrollment.create!(
      professor: @professor,
      student: @student,
      classroom: @classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
  end

  test "a mesma chamada duas vezes nao duplica a frequencia" do
    entries = [ { enrollment_id: @enrollment.id, status: "absent" } ]
    2.times do
      Attendance::CallSync.call(
        professor: @professor,
        classroom: @classroom,
        date: Date.new(2026, 12, 4),
        time_slot: "1º tempo",
        entries: entries
      )
    end

    records = AttendanceRecord.where(enrollment: @enrollment, attendance_date: Date.new(2026, 12, 4))
    assert_equal 1, records.count
    assert_equal "absent", records.first.status
    assert_equal 1, @professor.lessons.where(classroom: @classroom, lesson_date: Date.new(2026, 12, 4), siage_time_slot: "1º tempo").count
  end

  test "um segundo envio troca a falta por atraso no mesmo registro" do
    date = Date.new(2026, 12, 4)
    Attendance::CallSync.call(
      professor: @professor,
      classroom: @classroom,
      date: date,
      time_slot: "2º tempo",
      entries: [ { enrollment_id: @enrollment.id, status: "absent" } ]
    )
    Attendance::CallSync.call(
      professor: @professor,
      classroom: @classroom,
      date: date,
      time_slot: "2º tempo",
      entries: [ { enrollment_id: @enrollment.id, status: "late" } ]
    )

    record = AttendanceRecord.find_by!(enrollment: @enrollment, attendance_date: date)
    assert_equal "late", record.status
    assert_equal 1, AttendanceRecord.where(enrollment: @enrollment, attendance_date: date).count
  end
end
