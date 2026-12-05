require "test_helper"

class Bimester::ClosingChecklistTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "fecha-#{SecureRandom.hex(3)}@maestro.test",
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
    @alunos = 2.times.map do |index|
      aluno = @professor.students.create!(name: "Aluno #{index}")
      Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.new(2026, 2, 10), status: "active")
      aluno
    end
  end

  test "a tela reune as cinco conferencias e conta a prova sem nota uma vez" do
    aula = @professor.lessons.create!(classroom: @sala, course: @sala.course, lesson_date: Date.new(2026, 12, 1), theme: "Base")
    Activity.create!(
      lesson: aula,
      title: "Prova da Base",
      activity_type: "Prova",
      due_date: Date.new(2026, 12, 1),
      bimester: 4,
      weight: 1,
      visible_to_students: true
    )
    OfficialGrade.create!(
      student: @alunos.first,
      classroom: @sala,
      course: @sala.course,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      bimester: 4,
      period_average: 5,
      source: "siage",
      imported_at: Time.zone.local(2026, 12, 3, 10, 5),
      imported_by_professor: @professor
    )

    linhas = Bimester::ClosingReport.new(professor: @professor, classroom: @sala, bimester: 4).lines.index_by(&:key)

    assert_equal 1, linhas[:activities].count
    assert_equal 1, linhas[:recovery].count
    assert_equal 2, linhas[:council].count
    assert_equal 0, linhas[:calls].count
    assert linhas[:activities].path.include?("bimester=4")
    assert linhas[:council].path.include?("council_notes")
  end

  test "hoje mostra o atalho nos ultimos 20 dias do periodo" do
    dentro = Maestro::TodayBriefing.new(professor: @professor, date: Date.new(2026, 12, 5))
    fora = Maestro::TodayBriefing.new(professor: @professor, date: Date.new(2026, 11, 1))

    assert dentro.closing_window?
    assert_equal 4, dentro.closing_bimester
    assert_not fora.closing_window?
  end
end
