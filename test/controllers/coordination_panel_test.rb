require "test_helper"

class Coordination::PanelsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Coord",
      email: "coord-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    @professor.create_school!(name: "ECIT Painel")
    sign_in @professor
  end

  test "sem o papel a coordenacao volta para as configuracoes" do
    get coordenacao_path

    assert_redirected_to settings_path
  end

  test "coordenacao exporta o pdf da reuniao" do
    @professor.update!(coordinator: true)

    get coordenacao_path(format: :pdf)

    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF")
  end

  test "a turma da escola abre com o nome no Maestro Gestao" do
    @professor.update!(coordinator: true)
    grade = @professor.grade_levels.create!(name: "2º ano")
    @professor.classrooms.create!(name: "2ª H", school_year: 2026, grade_level: grade, active: true)
    Rails.cache.clear
    painel = Coordination::Painel.call(@professor, on: Date.current)
    turma = painel["turmas"].find { |item| item["name"] == "2ª H" }

    get coordenacao_turma_path(turma: turma["key"], ano: turma["year"])

    assert_response :success
    assert_includes response.body, "2ª H"
    assert_includes response.body, "Voltar ao Maestro Gestão"
  end
end
