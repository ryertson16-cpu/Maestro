require "test_helper"

class Schools::InheritTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @origem = criar_professor("origem")
    @novo = criar_professor("novo")
    serie = @origem.grade_levels.create!(name: "2º ano", active: true)
    curso = @origem.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    sala = @origem.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: serie,
      course: curso,
      active: true
    )
    sala.timetable_entries.create!(professor: @origem, weekday: 1, period: 1, time_slot: "1º tempo", course: curso)
    @origem.school_calendar_days.create!(day: Date.new(2026, 12, 25), kind: "holiday", name: "Natal")
    @origem.create_school!(name: "ECIT Dom Marcelo Pinto Carvalheira", regional: "3ª GRE — Campina Grande")
  end

  test "professor novo da mesma escola recebe calendario e horario" do
    escola = @novo.create_school!(name: "ecit dom marcelo pinto carvalheira")

    resultado = Schools::Inherit.new(professor: @novo, school: escola).call

    assert_equal 1, resultado.days
    assert_equal 1, resultado.slots
    assert_equal 1, resultado.classrooms
    assert @novo.school_calendar_days.exists?(day: Date.new(2026, 12, 25), kind: "holiday")
    sala = @novo.classrooms.find_by!(name: "2ª F", school_year: 2026)
    assert_equal 1, sala.timetable_entries.count
    assert_equal "Química", sala.timetable_entries.first.course.name
  end

  test "outra escola nao copia o caderno" do
    escola = @novo.create_school!(name: "Outra escola")

    resultado = Schools::Inherit.new(professor: @novo, school: escola).call

    assert_equal 0, resultado.days
    assert_equal 0, resultado.slots
    assert_equal 0, @novo.classrooms.count
  end

  def criar_professor(chave)
    Professor.create!(
      name: "Prof #{chave}",
      email: "#{chave}-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
  end
end
