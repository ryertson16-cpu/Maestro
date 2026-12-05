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
end
