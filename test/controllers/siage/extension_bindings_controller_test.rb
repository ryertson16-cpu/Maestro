require "test_helper"

class Siage::ExtensionBindingsControllerTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "vinculo-#{SecureRandom.hex(4)}@maestro.test",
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
    @professor.siage_classroom_bindings.create!(
      classroom: @sala,
      course: curso,
      siage_turma_id: "turma-2f-local",
      turma_name: "2ª SÉRIE F",
      componente: "Química"
    )
    @token = Siage::ExtensionToken.generate(@professor)
  end

  test "lista as turmas vinculadas para o seletor da extensao" do
    get siage_extension_bindings_path, headers: { "X-Maestro-Token" => @token }, as: :json

    assert_response :success
    vinculo = response.parsed_body["vinculos"].first
    assert_equal "turma-2f-local", vinculo["siage_turma_id"]
    assert_equal "2ª F", vinculo["turma"]
    assert_equal "Química", vinculo["componente"]
  end

  test "recusa a lista sem autenticacao" do
    get siage_extension_bindings_path, as: :json

    assert_response :unauthorized
  end
end
