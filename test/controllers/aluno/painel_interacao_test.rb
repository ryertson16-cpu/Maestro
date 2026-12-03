require "test_helper"

class Aluno::PainelInteracaoTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "interacao-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F", school_year: Date.current.year, grade_level: serie, course: curso, active: true, portal_ativo: true
    )
    @maria = @professor.students.create!(name: "ALERRANDRO VITOR DA S. SALES")
    Enrollment.create!(professor: @professor, student: @maria, classroom: @sala, enrolled_on: Date.current, status: "active")
    @maria.portal_account.update!(active: true, must_change_password: false, password: "segredo1", password_confirmation: "segredo1")
    aula = @professor.lessons.create!(classroom: @sala, course: curso, lesson_date: Date.current - 2, theme: "Ácidos")
    Activity.create!(
      lesson: aula, title: "Lista do 1º", activity_type: "Lista de exercícios",
      description: "Lista de exercícios", instructions: "Lista de exercícios",
      due_date: Date.current + 4, bimester: 1, weight: 1, visible_to_students: true
    )
    Activity.create!(
      lesson: aula, title: "Lista do 2º", activity_type: "Lista de exercícios",
      due_date: Date.current + 5, bimester: 2, weight: 1, visible_to_students: true
    )
    entregue = Activity.create!(
      lesson: aula, title: "Trabalho entregue", activity_type: "Trabalho em grupo",
      due_date: Date.current - 1, bimester: 1, weight: 1, visible_to_students: true
    )
    ActivitySubmission.create!(activity: entregue, student: @maria, professor: @professor, score: 8, submitted_on: Date.current - 1)
    3.times do |indice|
      AttendanceRecord.create!(professor: @professor, enrollment: @maria.enrollments.first, attendance_date: Date.current - (indice + 10), status: "present")
    end
    AttendanceRecord.create!(professor: @professor, enrollment: @maria.enrollments.first, attendance_date: Date.current - 14, status: "absent", notes: "segredo")
  end

  test "json do calendario e valido e o filtro marca os grupos" do
    post aluno_entrar_path, params: { nome: @maria.name, senha: "segredo1" }
    follow_redirect!
    get aluno_root_path

    assert_response :success
    json = response.body[/<script type="application\/json" id="portal-calendario-dados">(.*?)<\/script>/m, 1]
    assert json.present?
    refute_includes json, "&quot;"
    dados = JSON.parse(json)
    assert dados.is_a?(Array)
    assert dados.any? { |item| item["texto"].include?("Lista do 2º") }

    html = Nokogiri::HTML(response.body)
    ano = html.at_css(".portal-periodo[data-bimestre='ano']")
    assert_includes ano.text, "sem passar de 25%"
    assert_includes ano.text, "limite 25%"
    html.css(".portal-periodo").each do |bloco|
      next if bloco["data-bimestre"] == "ano"
      next unless bloco.text.include?("%")

      assert_not_includes bloco.text, "sem passar de 25%"
      assert_includes bloco.text, "limite 25%"
    end

    assert_includes response.body, "1º bimestre"
    assert_includes response.body, "Média parcial do ano"
    assert_includes response.body, "os quatro bimestres ainda não fecharam"
    assert_includes response.body, 'data-filtro="bimestre"'
    assert_includes response.body, 'data-grupo-atividade="a_fazer"'
    assert_includes response.body, 'data-grupo-atividade="entregues"'
    assert_includes response.body, "Descrição:"
    assert_not_includes response.body, "Instruções:"
    assert_includes response.body, "entregue em"
    assert_includes response.body, "Dezembro"
    assert_includes Rails.root.join("app/assets/stylesheets/portal_aluno.css").read, "[hidden]"
    assert_includes Rails.root.join("app/assets/stylesheets/portal_aluno.css").read, "display: none !important"
  end

  test "a media anual abaixo de 6 mostra a nota da recuperacao" do
    4.times do |indice|
      OfficialGrade.create!(
        student: @maria,
        classroom: @sala,
        course: @sala.course,
        imported_by_professor: @professor,
        bimester: indice + 1,
        disciplina: "Química",
        disciplina_key: OfficialGrade.chave("Química"),
        period_average: 5,
        source: "siage",
        imported_at: Time.current
      )
    end

    post aluno_entrar_path, params: { nome: @maria.name, senha: "segredo1" }
    follow_redirect!
    get aluno_root_path

    assert_response :success
    assert_includes response.body, "Média anual"
    assert_includes response.body, "Recuperação"
    assert_includes response.body, "Para ser aprovado, precisa tirar 5,0 na recuperação."
  end
end
