require "test_helper"

class Siage::OfficialGradeImporterTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "notas-#{SecureRandom.hex(4)}@maestro.test",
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
    @alerrandro = matricular("ALERRANDRO VITOR DA S. SALES")
    @maria = matricular("Maria Silva")
  end

  test "le virgula zero e vazio" do
    assert_nil Siage::ScoreText.parse("")
    assert_nil Siage::ScoreText.parse(nil)
    assert_equal 0, Siage::ScoreText.parse("0,0")
    assert_equal BigDecimal("7.5"), Siage::ScoreText.parse("7,5")
  end

  test "pede o bimestre quando a leitura nao trouxe o periodo" do
    preview = ler(bimester: nil)

    assert_equal false, preview["ok"]
    assert_equal "Escolha o bimestre.", preview["error"]
  end

  test "casa nome igual e manda nome diferente para a conferencia" do
    preview = ler(rows: [
      linha("MARIA SILVA", "8,0"),
      linha("ALERRANDRO VITOR DA SILVA ALVES", "6,5"),
      linha("PESSOA DE FORA", "4,0")
    ])

    assert_equal "Importando 3º bimestre — Química — 2ª F", preview["titulo"]
    assert_equal "novo", grupo(preview, "MARIA SILVA")
    assert_equal "nome_diferente", grupo(preview, "ALERRANDRO VITOR DA SILVA ALVES")
    assert_equal [ @alerrandro.id ], candidatos(preview, "ALERRANDRO VITOR DA SILVA ALVES")
    assert_equal "nao_reconhecido", grupo(preview, "PESSOA DE FORA")
    assert_equal 0, OfficialGrade.count
  end

  test "nome diferente so grava com a escolha do professor e corrige login e senha inicial" do
    conta = @alerrandro.portal_account
    assert conta.must_change_password?

    importacao = importar(rows: [ linha("ALERRANDRO VITOR DA SILVA ALVES", "6,5") ])
    Siage::OfficialGradeImporter.new(professor: @professor, import: importacao, escolhas: {}).call
    assert_equal 0, OfficialGrade.count
    assert_equal "ALERRANDRO VITOR DA S. SALES", @alerrandro.reload.name

    Siage::OfficialGradeImporter.new(
      professor: @professor,
      import: importacao,
      escolhas: { "0" => { "student_id" => @alerrandro.id.to_s, "rename" => "1" } }
    ).call

    @alerrandro.reload
    conta.reload
    assert_equal "ALERRANDRO VITOR DA SILVA ALVES", @alerrandro.name
    assert_equal "alerrandro vitor da silva alves", conta.login_normalizado
    assert conta.authenticate("alves")
    assert conta.must_change_password?
    evento = AuditEvent.find_by!(action: "corrigir_nome_siage", subject_id: @alerrandro.id)
    assert_equal true, evento.details["senha_inicial_redefinida"]
    assert_equal 1, OfficialGrade.count
  end

  test "nao troca a senha de quem ja trocou" do
    conta = @alerrandro.portal_account
    conta.update!(password: "segredo1", must_change_password: false)
    importacao = importar(rows: [ linha("ALERRANDRO VITOR DA SILVA ALVES", "6,5") ])

    Siage::OfficialGradeImporter.new(
      professor: @professor,
      import: importacao,
      escolhas: { "0" => { "student_id" => @alerrandro.id.to_s, "rename" => "1" } }
    ).call

    conta.reload
    assert_equal "alerrandro vitor da silva alves", conta.login_normalizado
    assert conta.authenticate("segredo1")
    assert_not conta.authenticate("alves")
    assert_equal false, AuditEvent.last.details["senha_inicial_redefinida"]
  end

  test "nao reconhecido sugere primeiro quem comeca igual e grava se o professor escolher" do
    joelyson = matricular("JOELYSON")
    ana = matricular("ANA COSTA")
    preview = ler(rows: [
      linha("MARIA SILVA", "8,0"),
      linha("JOELYSONN MARTINS ALMEIDA", "6,0")
    ])
    linha_siage = preview["linhas"].find { |item| item["siage_name"] == "JOELYSONN MARTINS ALMEIDA" }

    assert_equal "nao_reconhecido", linha_siage["grupo"]
    assert_equal [ joelyson.id, @alerrandro.id, ana.id ], linha_siage["candidates"].map { |item| item["id"] }
    assert_not_includes linha_siage["candidates"].map { |item| item["id"] }, @maria.id

    importacao = importar(rows: [
      linha("MARIA SILVA", "8,0"),
      linha("JOELYSONN MARTINS ALMEIDA", "6,0")
    ])
    Siage::OfficialGradeImporter.new(
      professor: @professor,
      import: importacao,
      escolhas: { linha_siage["key"] => { "student_id" => joelyson.id.to_s, "rename" => "1" } }
    ).call

    joelyson.reload
    assert_equal "JOELYSONN MARTINS ALMEIDA", joelyson.name
    assert_equal "joelysonn martins almeida", joelyson.portal_account.login_normalizado
    assert joelyson.portal_account.authenticate("almeida")
    assert_equal 2, OfficialGrade.count
  end

  test "nao reconhecido nao cria aluno e a segunda importacao atualiza" do
    importacao = importar(rows: [ linha("Maria Silva", "7,0"), linha("PESSOA DE FORA", "1,0") ])
    Siage::OfficialGradeImporter.new(professor: @professor, import: importacao, escolhas: {}).call

    assert_equal 1, OfficialGrade.count
    assert_nil Student.find_by(name: "PESSOA DE FORA")
    nota = OfficialGrade.last
    assert_equal BigDecimal("7.0"), nota.period_average

    de_novo = importar(rows: [ linha("Maria Silva", "8,5", unit1_score: "0,0", unit1_recovery: "") ])
    Siage::OfficialGradeImporter.new(professor: @professor, import: de_novo, escolhas: {}).call

    assert_equal 1, OfficialGrade.count
    nota.reload
    assert_equal BigDecimal("8.5"), nota.period_average
    assert_equal 0, nota.unit1_score
    assert_nil nota.unit1_recovery
  end

  test "destaca a media oficial diferente do caderno" do
    aula = @professor.lessons.create!(classroom: @sala, course: @sala.course, lesson_date: Date.current, theme: "Prova")
    atividade = Activity.create!(
      lesson: aula,
      title: "Prova",
      activity_type: "Prova",
      due_date: Date.current,
      bimester: 3,
      weight: 1,
      visible_to_students: true
    )
    ActivitySubmission.create!(activity: atividade, student: @maria, professor: @professor, score: 5.7)
    preview = ler(rows: [ linha("Maria Silva", "6,5") ])
    linha_maria = preview["linhas"].find { |item| item["siage_name"] == "Maria Silva" }

    assert linha_maria["diverge"]
    assert_equal "6.5", linha_maria["values"]["period_average"]
    assert_equal "5.7", linha_maria["caderno"]

    preview = ler(rows: [ linha("MARIA S. SILVA", "6,5") ])
    candidato = preview["linhas"].first["candidates"].find { |item| item["id"] == @maria.id }
    assert_equal "5.7", candidato["caderno"]
  end

  private

  def matricular(nome)
    aluno = @professor.students.create!(name: nome)
    Enrollment.create!(
      professor: @professor,
      student: aluno,
      classroom: @sala,
      enrolled_on: Date.current,
      status: "active"
    )
    aluno
  end

  def linha(nome, media, unit1_score: "7,0", unit1_recovery: "")
    {
      "name" => nome,
      "unit1_score" => unit1_score,
      "unit1_recovery" => unit1_recovery,
      "unit2_score" => "",
      "unit2_recovery" => "",
      "unit3_score" => "",
      "unit3_recovery" => "",
      "global_recovery" => "",
      "period_average" => media
    }
  end

  def ler(rows: [], bimester: 3)
    Siage::OfficialGradePreview.new(
      professor: @professor,
      payload: {
        "siage_turma_id" => "turma-2f",
        "componente" => "Química",
        "bimester" => bimester,
        "rows" => rows
      }
    ).as_json
  end

  def importar(rows:)
    Siage::OfficialGradeIntake.call(professor: @professor, payload: {
      "siage_turma_id" => "turma-2f",
      "componente" => "Química",
      "bimester" => 3,
      "rows" => rows
    })
  end

  def grupo(preview, nome)
    preview["linhas"].find { |item| item["siage_name"] == nome }["grupo"]
  end

  def candidatos(preview, nome)
    preview["linhas"].find { |item| item["siage_name"] == nome }["candidates"].map { |item| item["id"] }
  end
end