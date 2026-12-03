require "test_helper"

class Siage::GradeFetchesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "andamento-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123",
      cpf: "12345678901"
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
      siage_turma_id: "turma-2f",
      turma_name: "2ª F",
      componente: "Química"
    )
    sign_in @professor
  end

  test "o botão cria o pedido pendente" do
    assert_difference -> { GradeFetchRequest.count }, 1 do
      post fetch_siage_official_grades_path, params: { classroom_id: @sala.id, bimester: 3 }
    end

    assert_redirected_to siage_official_grades_path(buscar: GradeFetchRequest.last.id)
    assert_equal "pending", GradeFetchRequest.last.status
    assert_equal "turma-2f", GradeFetchRequest.last.siage_turma_id
  end

  test "a extensão registra a etapa e o erro" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    token = Siage::ExtensionToken.generate(@professor)

    post siage_extension_progress_path, params: {
      request_id: pedido.id,
      stage: "opening_classroom",
      status: "running",
      message: "Abrindo a turma",
      token: token
    }, as: :json

    assert_response :success
    assert_equal "Abrindo a turma", pedido.reload.message
    assert_equal "running", pedido.status

    post siage_extension_progress_path, params: {
      request_id: pedido.id,
      stage: "opening_classroom",
      status: "failed",
      message: "Não achei a turma 2ª F – Química na lista do SIAGE",
      token: token
    }, as: :json

    assert_equal "failed", pedido.reload.status
    assert_match "Não achei a turma", pedido.message
    envio = SiageShipment.where(professor: @professor, kind: "grade_fetch").newest.first
    assert_equal "failed", envio.status
    assert_match "Não achei a turma", envio.notes
  end
end
