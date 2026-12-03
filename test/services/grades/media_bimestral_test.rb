require "test_helper"

class Grades::MediaBimestralTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "media-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: serie,
      course: curso,
      active: true
    )
    @maria = @professor.students.create!(name: "Maria Silva")
    @joao = @professor.students.create!(name: "Joao Souza")
    [ @maria, @joao ].each do |aluno|
      Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.current, status: "active")
    end
  end

  test "a media exibida e a oficial quando existe e a do caderno quando nao" do
    oficial = nota(@maria, period_average: 5)
    assert_equal oficial.period_average, Grades::MediaBimestral.exibida(oficial: oficial, caderno: BigDecimal("8.0"))
    assert_equal BigDecimal("8.0"), Grades::MediaBimestral.exibida(oficial: nil, caderno: BigDecimal("8.0"))
    assert Grades::MediaBimestral.diverge?(oficial: oficial, caderno: BigDecimal("8.0"))
    assert_not Grades::MediaBimestral.diverge?(oficial: oficial, caderno: BigDecimal("5.0"))
  end

  test "o fechamento usa a media oficial e nao trata o aluno como sem nota" do
    nota(@maria, period_average: 5)
    relatorio = Bimester::ClosingReport.new(professor: @professor, classroom: @sala, bimester: 3)

    assert_equal BigDecimal("5.0"), relatorio.score_for(@maria)
    detalhes = relatorio.items.select { |item| item.label == @maria.name }.map(&:detail)
    assert_includes detalhes, "Média 5.0 abaixo de 6.0."
    assert_not_includes detalhes, "Sem média neste bimestre."
  end

  private

  def nota(aluno, period_average:)
    OfficialGrade.create!(
      student: aluno,
      classroom: @sala,
      course: @sala.course,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      bimester: 3,
      unit2_score: 0,
      period_average: period_average,
      source: "siage",
      imported_at: Time.zone.local(2026, 12, 3, 10, 5),
      imported_by_professor: @professor
    )
  end
end
