require "test_helper"

class Aluno::TemaTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    ENV.delete("PORTAL_RESPONSAVEIS_ATIVO")
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "tema-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
  end

  teardown do
    ENV.delete("PORTAL_RESPONSAVEIS_ATIVO")
  end

  test "a entrada do aluno usa o tema dourado e o logo" do
    get aluno_entrar_path

    assert_response :success
    assert_includes response.body, 'class="portal portal-aluno"'
    assert_includes response.body, "maestro-logo-aluno"
    assert_includes response.body, "Maestro · Portal do Aluno"
    assert_includes response.body, "portal_aluno"
    assert_not_includes response.body, "Sou responsável"
  end

  test "o painel do aluno mantem o tema" do
    grade = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    sala = @professor.classrooms.create!(
      name: "2ª F", school_year: Date.current.year, grade_level: grade, course: curso, active: true, portal_ativo: true
    )
    maria = @professor.students.create!(name: "Maria José da Silva")
    Enrollment.create!(professor: @professor, student: maria, classroom: sala, enrolled_on: Date.current, status: "active")
    maria.portal_account.update!(active: true)

    post aluno_entrar_path, params: { nome: maria.name, senha: "silva" }
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!

    assert_response :success
    assert_includes response.body, 'class="portal portal-aluno"'
    assert_includes response.body, "maestro-logo-aluno"
    assert_includes response.body, "Frequência"
  end

  test "a troca de senha do aluno tambem usa o tema" do
    grade = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    sala = @professor.classrooms.create!(
      name: "2ª F", school_year: Date.current.year, grade_level: grade, course: curso, active: true, portal_ativo: true
    )
    maria = @professor.students.create!(name: "Maria José da Silva")
    Enrollment.create!(professor: @professor, student: maria, classroom: sala, enrolled_on: Date.current, status: "active")
    maria.portal_account.update!(active: true)

    post aluno_entrar_path, params: { nome: maria.name, senha: "silva" }
    follow_redirect!

    assert_includes response.body, 'class="portal portal-aluno"'
    assert_includes response.body, "maestro-logo-aluno"
  end

  test "o login do professor aponta para o aluno e nao muda de tema" do
    get new_professor_session_path

    assert_response :success
    assert_includes response.body, "Acessar o Portal do Aluno"
    assert_includes response.body, aluno_entrar_path
    assert_includes response.body, "maestro-logo-aluno"
    assert_not_includes response.body, "Sou responsável"
    assert_includes response.body, '<body class="auth-body">'
    assert_no_match(/<body[^>]*portal-aluno/, response.body)
    assert_includes response.body, "Bem-vindo de volta"

    ENV["PORTAL_RESPONSAVEIS_ATIVO"] = "true"
    get new_professor_session_path
    assert_includes response.body, "Sou responsável"
    assert_includes response.body, responsavel_entrar_path
    assert_no_match(/<body[^>]*portal-aluno/, response.body)
  end

  test "o portal do responsavel fica com o tema atual" do
    get responsavel_entrar_path

    assert_response :success
    assert_includes response.body, 'class="portal"'
    assert_not_includes response.body, "portal-aluno"
    assert_not_includes response.body, "maestro-logo-aluno"
  end
end
