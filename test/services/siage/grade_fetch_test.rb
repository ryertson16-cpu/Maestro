require "test_helper"

class Siage::GradeFetchTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "busca-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    @curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: serie,
      course: @curso,
      active: true
    )
  end

  test "cria o pedido e substitui outro pendente" do
    primeiro = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 2)
    segundo = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)

    assert_equal "failed", primeiro.reload.status
    assert_equal "Cancelada por nova tentativa.", primeiro.message
    assert_equal "pending", segundo.status
    assert_equal 3, segundo.bimester
    assert_equal "Entrando no SIAGE", segundo.message
  end

  test "expira a etapa que passou de 30 segundos e guarda o relato" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 1)
    pedido.update!(
      stage_started_at: 31.seconds.ago,
      responded_at: 20.seconds.ago,
      detail: "botão Entrar clicado, sem redirecionamento",
      page_url: "https://professor.see.pb.gov.br/auth",
      page_title: "SIAGE"
    )

    pedido.expire_if_stale!

    assert_equal "failed", pedido.status
    assert_match "30 segundos", pedido.message
    assert_match "botão Entrar clicado, sem redirecionamento", pedido.message
    assert_match "https://professor.see.pb.gov.br/auth", pedido.message
  end

  test "a troca de pagina do SIAGE reinicia o prazo da etapa" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 1)
    pedido.update!(
      status: "running",
      stage_started_at: 20.seconds.ago,
      page_url: "https://professor.see.pb.gov.br/auth",
      detail: "login aceito"
    )

    Siage::GradeFetch.advance!(
      pedido,
      stage: "entering",
      status: "running",
      message: "Entrando no SIAGE",
      page_url: "https://professor.see.pb.gov.br/auth/selecionar-ano-matricula",
      page_title: "SIAGE | Professores",
      detail: "login aceito"
    )

    assert pedido.stage_started_at > 5.seconds.ago
    marcado = pedido.stage_started_at

    Siage::GradeFetch.advance!(
      pedido,
      stage: "entering",
      status: "running",
      message: "Selecionando ano letivo e matrícula",
      page_url: "https://professor.see.pb.gov.br/auth/selecionar-ano-matricula?ok=1"
    )

    assert_equal marcado.to_i, pedido.reload.stage_started_at.to_i
  end

  test "avisa quando a extensão não responde em 10 segundos" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 1)
    pedido.update_columns(created_at: 11.seconds.ago)

    pedido.expire_if_stale!

    assert_equal "failed", pedido.reload.status
    assert_equal "A extensão não respondeu. Confira se ela está ativa (versão 4.11.x) e recarregue a página.", pedido.message
  end

  test "casa a turma pelo nome e pelo componente" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    Siage::GradeFetch.propor_vinculo!(pedido, [
      { "turma" => "3ª SÉRIE K - AGROECOLOGIA", "componente" => "Física", "siage_turma_id" => "outra" },
      { "turma" => "2ª SÉRIE F - AGROECOLOGIA", "componente" => "Química", "siage_turma_id" => "turma-real" }
    ])

    assert_equal "awaiting_link", pedido.status
    assert_equal [ "turma-real" ], pedido.matches.map { |item| item["siage_turma_id"] }

    Siage::GradeFetch.confirmar_vinculo!(pedido, "turma-real")

    assert_equal "pending", pedido.reload.status
    assert_equal "turma-real", pedido.siage_turma_id
    assert_equal "turma-real", @sala.siage_classroom_bindings.first.siage_turma_id
  end

  test "diz quando a turma não aparece na lista" do
    pedido = Siage::GradeFetch.open!(professor: @professor, classroom: @sala, bimester: 3)
    Siage::GradeFetch.propor_vinculo!(pedido, [
      { "turma" => "3ª SÉRIE K", "componente" => "Física", "siage_turma_id" => "outra" }
    ])

    assert_equal "failed", pedido.status
    assert_equal "Não achei a turma 2ª F – Química na lista do SIAGE", pedido.message
  end
end
