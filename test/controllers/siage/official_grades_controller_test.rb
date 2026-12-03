require "test_helper"

class Siage::OfficialGradesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "notas-http-#{SecureRandom.hex(4)}@maestro.test",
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
      siage_turma_id: "turma-2f",
      turma_name: "2ª F",
      componente: "Química"
    )
    @maria = @professor.students.create!(name: "Maria Silva")
    Enrollment.create!(professor: @professor, student: @maria, classroom: @sala, enrolled_on: Date.current, status: "active")
    sign_in @professor
  end

  test "conferencia mostra o bimestre e cancelar descarta" do
    post siage_official_grades_path, params: { payload: payload.to_json }
    assert_response :see_other
    follow_redirect!
    assert_includes response.body, "Importando 3º bimestre — Química — 2ª F"
    assert_includes response.body, "Novos"

    post cancel_siage_official_grades_path
    assert_response :see_other
    follow_redirect!
    assert_includes response.body, "Leitura descartada. Nada foi gravado."
    assert_equal "cancelled", @professor.official_grade_imports.newest.first.status
    assert_equal 0, OfficialGrade.count
  end

  test "o json de exemplo da 2a F chega na conferencia" do
    @professor.siage_classroom_bindings.update_all(siage_turma_id: "turma-2f-local")
    parecido = @professor.students.create!(name: "ALERRANDRO VITOR DA S. SALES")
    Enrollment.create!(professor: @professor, student: parecido, classroom: @sala, enrolled_on: Date.current, status: "active")

    post siage_official_grades_path, params: { payload: exemplo_da_2a_f }
    assert_response :see_other
    follow_redirect!
    assert_response :success
    assert_includes response.body, "Importando 3º bimestre — Química — 2ª F"
    assert_includes response.body, "ALERRANDRO VITOR DA SILVA ALVES"
    assert_includes response.body, "PESSOA QUE NAO EXISTE"
    assert_includes response.body, "1ª un.: 7,0 · 2ª un.: 8,0 · 3ª un.: 6,0 (rec. 7,0) · Média: 6,5"
    assert_includes response.body, "O login do aluno passa a ser este nome."
    assert_select "input[type=checkbox][value='1']" do |caixas|
      assert caixas.none? { |caixa| caixa["checked"] }
    end
  end

  test "nao reconhecido mostra o seletor e sugere primeiro o nome que comeca igual" do
    joelyson = @professor.students.create!(name: "JOELYSON")
    ana = @professor.students.create!(name: "ANA COSTA")
    [ joelyson, ana ].each do |aluno|
      Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.current, status: "active")
    end

    post siage_official_grades_path, params: { payload: {
      siage_turma_id: "turma-2f",
      componente: "Química",
      bimester: 3,
      rows: [
        { name: "Maria Silva", unit1_score: "7,0", unit1_recovery: "", unit2_score: "", unit2_recovery: "", unit3_score: "", unit3_recovery: "", global_recovery: "", period_average: "8,0" },
        { name: "JOELYSONN MARTINS ALMEIDA", unit1_score: "", unit1_recovery: "", unit2_score: "", unit2_recovery: "", unit3_score: "", unit3_recovery: "", global_recovery: "", period_average: "6,0" }
      ]
    }.to_json }
    assert_response :see_other
    follow_redirect!

    assert_includes response.body, "Não reconhecidos"
    assert_includes response.body, "Não gravar esta linha"
    assert_includes response.body, "Corrigir o nome no Maestro para o nome oficial do SIAGE"
    assert_includes response.body, "O login do aluno passa a ser este nome."
    opcoes = Nokogiri::HTML(response.body).css("select[data-siage-aluno] option").map { |item| item.text.squish }
    assert_equal [ "Não gravar esta linha", "JOELYSON", "ANA COSTA" ], opcoes
    assert_select "input[type=checkbox][value='1']" do |caixas|
      assert caixas.none? { |caixa| caixa["checked"] }
    end
  end

  test "sem o vinculo o erro fica na pagina e o json continua no campo" do
    post siage_official_grades_path, params: { payload: exemplo_da_2a_f }
    assert_response :unprocessable_entity
    assert_includes response.body, "Não achei a turma turma-2f-local"
    assert_includes response.body, "ALERRANDRO VITOR DA SILVA ALVES"
  end

  test "json invalido aparece na tela" do
    post siage_official_grades_path, params: { payload: "{ sem aspas" }
    assert_response :unprocessable_entity
    assert_includes response.body, "O JSON está inválido"
  end

  test "confirmar grava e a extensao exige o bimestre" do
    post siage_extension_official_grades_path, params: payload.except(:bimester), as: :json
    assert_response :success
    assert_equal "Escolha o bimestre.", response.parsed_body["error"]

    post siage_extension_official_grades_path, params: payload, as: :json
    assert_equal "pending_review", response.parsed_body["status"]

    post apply_siage_official_grades_path
    assert_response :see_other
    follow_redirect!
    assert_includes response.body, "1 nota gravada · 0 nomes corrigidos · 0 linhas não gravadas"
    assert_equal 1, OfficialGrade.where(student: @maria, bimester: 3).count
  end

  private

  def exemplo_da_2a_f
    {
      siage_turma_id: "turma-2f-local",
      componente: "Química",
      bimester: 3,
      rows: [
        {
          name: "ALERRANDRO VITOR DA SILVA ALVES",
          unit1_score: "7,0",
          unit1_recovery: "",
          unit2_score: "8,0",
          unit2_recovery: "",
          unit3_score: "6,0",
          unit3_recovery: "7,0",
          global_recovery: "",
          period_average: "6,5"
        },
        {
          name: "PESSOA QUE NAO EXISTE",
          unit1_score: "",
          unit1_recovery: "",
          unit2_score: "",
          unit2_recovery: "",
          unit3_score: "",
          unit3_recovery: "",
          global_recovery: "",
          period_average: "4,0"
        }
      ]
    }.to_json
  end

  def payload
    {
      siage_turma_id: "turma-2f",
      componente: "Química",
      bimester: 3,
      rows: [
        {
          name: "Maria Silva",
          unit1_score: "7,0",
          unit1_recovery: "",
          unit2_score: "",
          unit2_recovery: "",
          unit3_score: "",
          unit3_recovery: "",
          global_recovery: "",
          period_average: "7,0"
        }
      ]
    }
  end
end