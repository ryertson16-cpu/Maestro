require "test_helper"

class Monitoring::BuscaAtivaTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "busca-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "3º ano")
    @classroom = @professor.classrooms.create!(
      name: "3ª N",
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
    @on = Date.new(2026, 12, 5)
  end

  test "tres faltas em dias letivos entram na lista e o feriado no meio nao quebra a sequencia" do
    @professor.school_calendar_days.create!(day: Date.new(2026, 12, 3), kind: "holiday", name: "Feriado")
    marcar(Date.new(2026, 12, 1), "absent")
    marcar(Date.new(2026, 12, 2), "absent")
    marcar(Date.new(2026, 12, 4), "absent")

    entry = Monitoring::BuscaAtiva.call(@professor, on: @on).first

    assert_equal 3, entry.streak
    assert_includes entry.reasons.first, "3 faltas"
    assert_equal @student, entry.student
  end

  test "frequencia abaixo de 75 entra mesmo com uma falta so" do
    marcar(Date.new(2026, 12, 3), "present")
    marcar(Date.new(2026, 12, 4), "absent")

    entry = Monitoring::BuscaAtiva.call(@professor, on: @on).first

    assert_equal 1, entry.streak
    assert_includes entry.reasons.join, "50"
  end

  test "presenca conta duas faltas seguidas antes de entrar na busca ativa" do
    marcar(Date.new(2026, 11, 30), "present")
    marcar(Date.new(2026, 12, 1), "present")
    marcar(Date.new(2026, 12, 2), "present")
    marcar(Date.new(2026, 12, 3), "present")
    marcar(Date.new(2026, 12, 4), "absent")

    presenca = Monitoring::BuscaAtiva.presenca(@professor, @enrollment, on: @on)

    assert_equal 1, presenca.streak
    assert_equal 1, presenca.absences
    assert_empty Monitoring::BuscaAtiva.call(@professor, on: @on)
  end

  test "falta de dezembro nao entra na frequencia do primeiro bimestre" do
    marcar(Date.new(2026, 12, 4), "absent")

    presenca = Monitoring::BuscaAtiva.presenca(@professor, @enrollment, on: @on, bimester: 1)

    assert_equal 0, presenca.absences
    assert_nil presenca.percentage
  end

  private

  def marcar(date, status)
    AttendanceRecord.create!(
      professor: @professor,
      enrollment: @enrollment,
      attendance_date: date,
      status: status
    )
  end
end
