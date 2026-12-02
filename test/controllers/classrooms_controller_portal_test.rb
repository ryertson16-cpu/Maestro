require "test_helper"

class ClassroomsControllerPortalTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = criar_professor("Ana")
    @outro = criar_professor("Bruno")
    sign_in @professor
    @sala = criar_sala(@professor, "2ª A")
    @aluno = criar_aluno(@professor, "Maria José da Silva", @sala)
  end

  test "ativar a turma libera a conta e nao religa quem foi bloqueado" do
    bloqueado = criar_aluno(@professor, "Pedro Alves", @sala)
    PortalAccounts::Acesso.bloquear!(bloqueado.portal_account)

    post ativar_portal_classroom_path(@sala)

    assert_redirected_to classroom_path(@sala)
    assert @sala.reload.portal_ativo?
    assert @aluno.reload.portal_account.active?
    assert_not bloqueado.reload.portal_account.active?
    assert bloqueado.portal_account.bloqueado?

    post ativar_portal_classroom_path(@sala)
    assert_not bloqueado.reload.portal_account.active?
  end

  test "outro professor nao ativa a turma" do
    sign_in @outro

    post ativar_portal_classroom_path(@sala)
    assert_response :not_found
    assert_not @sala.reload.portal_ativo?
  end

  test "pagina de acessos traz nome endereco e instrucao da senha" do
    get portal_acessos_classroom_path(@sala)

    assert_response :success
    assert_includes response.body, "Maria José da Silva"
    assert_includes response.body, aluno_entrar_url
    assert_includes response.body, "Senha inicial: seu último sobrenome; você deverá trocá-la no primeiro acesso."
  end

  test "ativar pela tela libera o login de um nome com ponto e abreviacao" do
    aluno = criar_aluno(@professor, "ALERRANDRO VITOR DA S. SALES", @sala)

    post ativar_portal_classroom_path(@sala)
    assert_redirected_to classroom_path(@sala)
    follow_redirect!
    assert_includes response.body, "Portal ativado para os alunos desta turma."
    assert_includes response.body, "O portal desta turma está ativo."
    assert_not_includes response.body, "Os alunos ainda não entram"
    assert @sala.reload.portal_ativo?
    assert aluno.reload.portal_account.active?
    assert_equal "alerrandro vitor da s sales", aluno.portal_account.login_normalizado
    assert_equal true, BCrypt::Password.new(aluno.portal_account.password_digest) == "sales"

    post aluno_entrar_path, params: { nome: "ALERRANDRO VITOR DA S. SALES", senha: "sales" }
    assert_redirected_to aluno_trocar_senha_path
  end

  private

  def criar_professor(nome)
    Professor.create!(
      name: nome,
      email: "portal-turma-#{nome.parameterize}-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
  end

  def criar_sala(professor, nome)
    serie = professor.grade_levels.create!(name: "2º ano", active: true)
    curso = professor.courses.create!(name: "Matemática", knowledge_area: "matematica", active: true)
    professor.classrooms.create!(
      name: nome,
      school_year: Date.current.year,
      grade_level: serie,
      course: curso,
      active: true
    )
  end

  def criar_aluno(professor, nome, sala)
    aluno = professor.students.create!(name: nome)
    Enrollment.create!(
      professor: professor,
      student: aluno,
      classroom: sala,
      enrolled_on: Date.current,
      status: "active"
    )
    aluno
  end
end
