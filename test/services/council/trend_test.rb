require "test_helper"

class Council::TrendTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "conselho-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @student = Student.create!(name: "Maria Gabriela", professor: @professor)
    @enrollment = Enrollment.create!(
      professor: @professor,
      classroom: @classroom,
      student: @student,
      status: "active",
      enrolled_on: Date.new(2026, 2, 10)
    )
  end

  test "frequencia maior que a do bimestre anterior marca melhora no parecer" do
    [Date.new(2026, 3, 2), Date.new(2026, 3, 3)].each do |day|
      AttendanceRecord.create!(
        professor: @professor,
        enrollment: @enrollment,
        attendance_date: day,
        status: "absent"
      )
    end
    [Date.new(2026, 5, 4), Date.new(2026, 5, 5)].each do |day|
      AttendanceRecord.create!(
        professor: @professor,
        enrollment: @enrollment,
        attendance_date: day,
        status: "present"
      )
    end

    built = Council::NoteBuilder.new(
      professor: @professor,
      classroom: @classroom,
      student: @student,
      bimester: 2
    ).call

    assert_equal "melhorou", built.trend
    assert_includes built.body, "1º bimestre"
    assert_includes built.body, "tendência é de melhora"
    assert_equal 0.0, built.snapshot.dig("previous", "frequency")
    assert_equal 100.0, built.snapshot.dig("current", "frequency")
  end

  test "sem bimestre anterior o parecer nao inventa tendencia" do
    built = Council::NoteBuilder.new(
      professor: @professor,
      classroom: @classroom,
      student: @student,
      bimester: 1
    ).call

    assert_nil built.trend
    assert_includes built.body, "Ainda não há bimestre anterior"
  end
end
