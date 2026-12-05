require "test_helper"

class GradeLevels::TreeTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "mapa-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
  end

  test "mostra so o formato e os anos das turmas do professor" do
    tecnico = @professor.grade_levels.create!(name: "Integral Técnico", active: true)
    segundo = @professor.grade_levels.create!(name: "2º ano", active: true)
    terceiro = @professor.grade_levels.create!(name: "3º ano", active: true)
    curso = @professor.school_courses.create!(name: "INFORMÁTICA", active: true)
    sala(name: "2ª F", grade_level: tecnico, school_course: curso, shift: "full_time")
    sala(name: "2ª G", grade_level: segundo, school_course: curso, shift: "full_time")
    sala(name: "3ª H", grade_level: terceiro, school_course: curso, shift: "full_time")

    branches = GradeLevels::Tree.call(@professor)

    assert_equal [ :integral_tecnico, :integral, :regular ], branches.map { |branch| branch[:key] }
    assert_equal 3, branches.first[:count]
    assert_equal [ 0, 0 ], branches[1..].map { |branch| branch[:count] }
    assert_equal [ "2º ano", "3º ano" ], branches.first[:years].map { |year| year[:label] }
    assert_equal [ 2, 1 ], branches.first[:years].map { |year| year[:count] }
  end

  test "separa integral tecnico, integral e regular conforme a turma" do
    tecnico = @professor.grade_levels.create!(name: "Integral Técnico", active: true)
    integral = @professor.grade_levels.create!(name: "Integral", active: true)
    regular = @professor.grade_levels.create!(name: "Regular", active: true)
    sala(name: "1ª A", grade_level: tecnico, shift: "full_time")
    sala(name: "2ª B", grade_level: integral, shift: "full_time")
    sala(name: "3ª C", grade_level: regular, shift: "morning")
    sala(name: "1ª D", grade_level: regular, shift: "morning")

    branches = GradeLevels::Tree.call(@professor)

    assert_equal [ :integral_tecnico, :integral, :regular ], branches.map { |branch| branch[:key] }
    assert_equal [ "1º ano" ], branches[0][:years].map { |year| year[:label] }
    assert_equal [ "2º ano" ], branches[1][:years].map { |year| year[:label] }
    assert_equal [ "1º ano", "3º ano" ], branches[2][:years].map { |year| year[:label] }
  end

  private

  def sala(name:, grade_level:, shift:, school_course: nil)
    @professor.classrooms.create!(
      name: name,
      school_year: 2026,
      grade_level: grade_level,
      school_course: school_course,
      shift: shift,
      active: true
    )
  end
end
