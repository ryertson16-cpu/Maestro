require "test_helper"

class ClassroomsControllerGerarAulasTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "aulas-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: serie,
      course: curso,
      active: true
    )
    @aluno = @professor.students.create!(name: "Maria Silva")
    Enrollment.create!(professor: @professor, student: @aluno, classroom: @sala, enrolled_on: Date.new(2026, 12, 1), status: "active")
    @segunda = Date.new(2026, 12, 7)
    TimetableEntry.create!(professor: @professor, classroom: @sala, course: curso, weekday: 1, period: 1, time_slot: "1º tempo")
    TimetableEntry.create!(professor: @professor, classroom: @sala, course: curso, weekday: 1, period: 2, time_slot: "2º tempo")
    sign_in @professor
  end

  test "o intervalo cria as aulas do horario e a extensao recebe data e tempos" do
    SchoolCalendarDay.create!(professor: @professor, day: @segunda + 7, kind: "holiday", name: "Feriado")

    post gerar_aulas_classroom_path(@sala), params: { starts_on: @segunda, ends_on: @segunda + 7 }

    assert_redirected_to classroom_path(@sala)
    assert_match(/Criei 2 aulas/, flash[:notice])
    aulas = @professor.lessons.where(classroom: @sala).order(:siage_time_slot)
    assert_equal [ @segunda, @segunda ], aulas.map(&:lesson_date)
    assert_equal [ "1º tempo", "2º tempo" ], aulas.map(&:siage_time_slot)

    job = Siage::SpreadsheetBuilder.new(professor: @professor, classroom: @sala, lessons: aulas).as_job
    enviadas = job["grupos"].first["aulas"]
    assert_equal 1, enviadas.size
    assert_equal @segunda.iso8601, enviadas.first["data"]
    assert_equal %w[1 2], enviadas.first["tempos"].sort
    assert_equal "pendente", enviadas.first["estado"]

    post gerar_aulas_classroom_path(@sala), params: { starts_on: @segunda, ends_on: @segunda }
    assert_match(/já existiam/, flash[:notice])
    assert_equal 2, @professor.lessons.where(classroom: @sala).count
  end

  test "sem horario a turma nao gera aula" do
    TimetableEntry.where(classroom: @sala).delete_all

    post gerar_aulas_classroom_path(@sala), params: { starts_on: @segunda, ends_on: @segunda }

    assert_redirected_to classroom_path(@sala)
    assert_match(/ainda não tem horário/, flash[:alert])
    assert_equal 0, @professor.lessons.where(classroom: @sala).count
  end
end
