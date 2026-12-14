require "test_helper"

class GradesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "notas-pagina-#{SecureRandom.hex(3)}@maestro.test",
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
    @maria = @professor.students.create!(name: "Maria Silva")
    @joao = @professor.students.create!(name: "Joao Souza")
    [ @maria, @joao ].each do |aluno|
      Enrollment.create!(professor: @professor, student: aluno, classroom: @sala, enrolled_on: Date.current, status: "active")
    end
    sign_in @professor
  end

  test "bimestre so com notas oficiais preenche tabela e cards" do
    nota(@maria, period_average: 7, unit1_score: 7, unit2_score: 0)

    get grades_path(classroom_id: @sala.id, bimester: 3)

    assert_response :success
    assert_includes response.body, "Oficial (SIAGE)"
    assert_includes response.body, "importado em #{I18n.l(Time.zone.local(2026, 12, 3, 10, 5), format: :default)}"
    assert_includes response.body, "7,0"
    assert_includes response.body, "0,0"
    assert_includes response.body, "sem nota no SIAGE"
    assert_includes response.body, "2 no Maestro · 1 no SIAGE"
    assert_includes response.body, "(SIAGE)"
    assert_includes response.body, "Atualizar do SIAGE"
    assert_not_includes response.body, "Nenhuma atividade neste bimestre."

    get grades_path(classroom_id: @sala.id, bimester: 4)
    assert_includes response.body, "Nenhuma atividade neste bimestre."
  end

  test "bimestre so com atividades mantem a tabela do caderno" do
    criar_atividade("Prova do caderno", 8)

    get grades_path(classroom_id: @sala.id, bimester: 3)

    assert_response :success
    assert_includes response.body, "Prova do caderno"
    assert_includes response.body, "Aprovado"
    assert_not_includes response.body, "Oficial (SIAGE)"
    assert_not_includes response.body, "(SIAGE)"
    assert_not_includes response.body, "sem nota no SIAGE"
    assert_not_includes response.body, "Nenhuma atividade neste bimestre."
  end

  test "bimestre com os dois destaca a divergencia e os cards usam o SIAGE" do
    criar_atividade("Prova do caderno", 8)
    nota(@maria, period_average: 5, unit1_score: 5)

    get grades_path(classroom_id: @sala.id, bimester: 3)

    assert_response :success
    assert_includes response.body, "Prova do caderno"
    assert_includes response.body, "Média do caderno"
    assert_includes response.body, "grades-diverge"
    assert_includes response.body, "5,0"
    assert_includes response.body, "8,0"
    assert_includes response.body, "(SIAGE)"
    assert_includes response.body, "5,00"
    assert_includes response.body, "Recuperação"
  end

  test "o boletim exportado usa a media oficial" do
    criar_atividade("Prova do caderno", 8)
    nota(@maria, period_average: 5, unit1_score: 5)

    get grades_report_path(classroom_id: @sala.id, bimester: 3)

    assert_equal "application/pdf", response.media_type
    assert_includes response.body, "5.0"
  end

  test "a aba da media anual reune os quatro bimestres e a situacao" do
    ana = @professor.students.create!(name: "Ana Lima")
    Enrollment.create!(professor: @professor, student: ana, classroom: @sala, enrolled_on: Date.current, status: "active")
    [ 7, 7, 7, 7 ].each_with_index { |media, indice| nota_no_bimestre(ana, indice + 1, media) }
    [ 5, 5, 5, 5 ].each_with_index { |media, indice| nota_no_bimestre(@maria, indice + 1, media) }
    nota_no_bimestre(@joao, 1, 8)

    get grades_path(classroom_id: @sala.id, bimester: "ano")

    assert_response :success
    html = Nokogiri::HTML(response.body)
    linha_ana = html.at_xpath("//tr[td[contains(., 'Ana Lima')]]")
    linha_maria = html.at_xpath("//tr[td[contains(., 'Maria Silva')]]")
    linha_joao = html.at_xpath("//tr[td[contains(., 'Joao Souza')]]")

    assert_includes linha_ana.text, "7,00"
    assert_includes linha_ana.at_css(".status-aprovado").text, "Aprovado"
    assert_includes linha_maria.text, "5,00"
    assert_includes linha_maria.at_css(".status-recuperacao").text, "Recuperação"
    assert_nil linha_joao.at_css(".status-aprovado")
    assert_nil linha_joao.at_css(".status-recuperacao")
    assert_select "a", text: "Relatório da média anual"
    assert_select "a", text: "Mensagem do grupo"
    assert_select "a", text: "Recuperação final"
  end

  test "recuperacao final lista quem esta abaixo de 6 e a nota da tabela" do
    [ 7, 7, 7, 7 ].each_with_index { |media, indice| nota_no_bimestre(@joao, indice + 1, media) }
    [ 5, 5, 5, 5 ].each_with_index { |media, indice| nota_no_bimestre(@maria, indice + 1, media) }
    baixo = @professor.students.create!(name: "Pedro Baixo")
    Enrollment.create!(professor: @professor, student: baixo, classroom: @sala, enrolled_on: Date.current, status: "active")
    [ 1, 1, 1, 1 ].each_with_index { |media, indice| nota_no_bimestre(baixo, indice + 1, media) }

    get final_recovery_grades_path(classroom_id: @sala.id)

    assert_response :success
    assert_includes response.body, "Maria Silva"
    assert_includes response.body, "5,0"
    assert_includes response.body, "Pedro Baixo"
    assert_includes response.body, "Acima de 10"
    assert_includes response.body, "Reprovado"
    assert_not_includes response.body, "Joao Souza"

    post save_final_recovery_grades_path, params: {
      classroom_id: @sala.id,
      scores: { @maria.id => "5,0" }
    }

    assert_redirected_to final_recovery_grades_path(classroom_id: @sala.id)
    follow_redirect!
    linha = Nokogiri::HTML(response.body).at_xpath("//tr[td[contains(., 'Maria Silva')]]")
    assert_includes linha.at_css(".status-aprovado").text, "Aprovado"

    post save_final_recovery_grades_path, params: {
      classroom_id: @sala.id,
      scores: { @maria.id => "4.9" }
    }
    follow_redirect!
    linha = Nokogiri::HTML(response.body).at_xpath("//tr[td[contains(., 'Maria Silva')]]")
    assert_includes linha.at_css(".status-reprovado").text, "Reprovado"
  end

  test "o relatorio da media anual sai em pdf com a tabela da tela" do
    [ 7, 7, 7, 7 ].each_with_index { |media, indice| nota_no_bimestre(@maria, indice + 1, media) }

    get annual_grades_report_path(classroom_id: @sala.id)

    assert_equal "application/pdf", response.media_type
    texto = PDF::Reader.new(StringIO.new(response.body)).pages.map(&:text).join("\n")
    assert_includes texto, "Maria Silva"
    assert_includes texto, "7,00"
    assert_includes texto, "Aprovado"
    assert_includes texto, "média da turma"
  end

  test "a mensagem do grupo resume a media anual e cita quem ficou em recuperacao" do
    [ 7, 7, 7, 7 ].each_with_index { |media, indice| nota_no_bimestre(@joao, indice + 1, media) }
    [ 5, 5, 5, 5 ].each_with_index { |media, indice| nota_no_bimestre(@maria, indice + 1, media) }

    get annual_grades_notice_path(classroom_id: @sala.id)

    assert_response :success
    texto = Nokogiri::HTML(response.body).at_css("textarea").text
    assert_includes texto, "Média anual"
    assert_includes texto, "2ª F"
    assert_includes texto, "Química"
    assert_includes texto, "Aprovados: 1"
    assert_includes texto, "Em recuperação: 1"
    assert_includes texto, "Maria Silva — média 5,00"
    assert_not_includes texto, "Joao Souza"
    assert_select "button", text: "Copiar mensagem"
  end

  private

  def nota_no_bimestre(aluno, bimestre, media)
    OfficialGrade.create!(
      student: aluno,
      classroom: @sala,
      course: @sala.course,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      bimester: bimestre,
      period_average: media,
      source: "siage",
      imported_at: Time.current,
      imported_by_professor: @professor
    )
  end

  def nota(aluno, period_average:, unit1_score: nil, unit2_score: nil)
    OfficialGrade.create!(
      student: aluno,
      classroom: @sala,
      course: @sala.course,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      bimester: 3,
      unit1_score: unit1_score,
      unit2_score: unit2_score,
      period_average: period_average,
      source: "siage",
      imported_at: Time.zone.local(2026, 12, 3, 10, 5),
      imported_by_professor: @professor
    )
  end

  def criar_atividade(titulo, score)
    aula = @professor.lessons.create!(
      classroom: @sala,
      course: @sala.course,
      lesson_date: Date.current,
      theme: titulo
    )
    atividade = Activity.create!(
      lesson: aula,
      title: titulo,
      activity_type: "Prova",
      due_date: Date.current,
      bimester: 3,
      weight: 1,
      visible_to_students: true
    )
    ActivitySubmission.create!(activity: atividade, student: @maria, professor: @professor, score: score)
    atividade
  end
end
