require "test_helper"

class CoursesIndexTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "cursos-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    @professor.create_school!(name: "ECIT Dom Marcelo")
    @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    sign_in @professor
  end

  test "a pagina separa disciplina nivel e curso" do
    get courses_path

    assert_response :success
    assert_includes response.body, "ECIT Dom Marcelo"
    assert_includes response.body, "Disciplinas por área"
    assert_includes response.body, "Química"
    assert_includes response.body, "Níveis de ensino"
    assert_includes response.body, "Cursos da escola"
    assert_not_includes response.body, "Cursos e disciplinas"
    assert_not_includes response.body, "Nenhuma descrição informada"
  end

  test "o integral tecnico fica acima dos anos" do
    tecnico = @professor.grade_levels.create!(name: "Integral Técnico", active: true)
    segundo = @professor.grade_levels.create!(name: "2º ano", active: true)
    @professor.grade_levels.create!(name: "3º ano", active: true)
    curso = @professor.school_courses.create!(name: "INFORMÁTICA", active: true)
    @professor.classrooms.create!(name: "2ª F", school_year: 2026, grade_level: tecnico, school_course: curso, shift: "full_time", active: true)
    @professor.classrooms.create!(name: "3ª H", school_year: 2026, grade_level: segundo, school_course: curso, shift: "full_time", active: true)

    get courses_path

    assert_response :success
    assert_match(/grade-level-map-root[\s\S]*Integral Técnico[\s\S]*discipline-status active[\s\S]*grade-level-map-children[\s\S]*2º ano[\s\S]*3º ano/, response.body)
    assert_includes response.body, "discipline-status inactive"
    assert_includes response.body, "Inativo"
  end
end
