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

  test "tentar de novo cancela o pedido anterior e recomeça" do
    velho = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    velho.update!(status: "failed", message: "A etapa passou de 30 segundos: Entrando no SIAGE.")

    assert_difference -> { GradeFetchRequest.count }, 1 do
      post fetch_siage_official_grades_path, params: { classroom_id: @sala.id, bimester: 3 }
    end

    novo = GradeFetchRequest.order(:id).last
    assert_not_equal velho.id, novo.id
    assert_equal "pending", novo.status
    assert_equal "Entrando no SIAGE", novo.message
    follow_redirect!
    assert_includes response.body, "Entrando no SIAGE"
    assert_includes response.body, "data-siage-auto"
  end

  test "a extensão registra a etapa e o erro" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    token = Siage::ExtensionToken.generate(@professor)

    post siage_extension_progress_path, params: {
      request_id: pedido.id,
      stage: "entering",
      status: "running",
      message: "Entrando no SIAGE",
      page_url: "https://professor.see.pb.gov.br/auth",
      page_title: "Login",
      detail: "campo CPF não encontrado",
      token: token
    }, as: :json

    assert_response :success
    pedido.reload
    assert_equal "campo CPF não encontrado", pedido.detail
    assert_equal "https://professor.see.pb.gov.br/auth", pedido.page_url
    comeco = pedido.stage_started_at

    post siage_extension_progress_path, params: {
      request_id: pedido.id,
      stage: "entering",
      status: "running",
      message: "Entrando no SIAGE",
      detail: "botão Entrar clicado, sem redirecionamento",
      token: token
    }, as: :json

    assert_equal comeco.to_i, pedido.reload.stage_started_at.to_i
    assert_equal "botão Entrar clicado, sem redirecionamento", pedido.detail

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

  test "a consulta avisa quando a turma precisa de confirmacao" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    pedido.update!(status: "awaiting_link", message: "Confirme a turma do SIAGE.")

    get siage_grade_fetch_status_path

    assert_response :success
    corpo = JSON.parse(response.body)
    assert_equal true, corpo["awaiting_link"]
    assert_equal false, corpo["failed"]
  end
end
