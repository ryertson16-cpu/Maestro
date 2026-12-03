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

  test "ativar cria a conta de quem nao tem e informa os pendentes" do
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    novo = criar_aluno(@professor, "Helena Prado", @sala)
    rafael = criar_aluno(@professor, "Rafael Costa", @sala)
    lima = criar_aluno(@professor, "Rafael Costa Lima", @sala)
    fora = criar_aluno(@professor, "Otavio Nunes", @sala)
    fora.enrollments.first.update!(status: "cancelled")
    [ novo, rafael, lima, fora ].each { |aluno| apagar_conta(aluno) }

    assert_difference "PortalAccount.count", 1 do
      post ativar_portal_classroom_path(@sala)
    end

    assert_redirected_to classroom_path(@sala)
    follow_redirect!
    assert_includes response.body, "1 conta criada"
    assert_includes response.body, "2 ficaram em Vínculos pendentes"
    novo.reload
    assert novo.portal_account.must_change_password?
    assert novo.portal_account.active?
    assert_equal true, BCrypt::Password.new(novo.portal_account.password_digest) == "prado"
    assert_nil rafael.reload.portal_account_id
    assert_nil lima.reload.portal_account_id
    assert_nil fora.reload.portal_account_id
    assert @sala.reload.portal_ativo?

    assert_no_difference "PortalAccount.count" do
      post ativar_portal_classroom_path(@sala)
    end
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
    assert_includes response.body, "Portal ativado. 0 contas criadas. 0 ficaram em Vínculos pendentes."
    assert_includes response.body, "O portal desta turma está ativo."
    assert_not_includes response.body, "Os alunos ainda não entram"
    assert @sala.reload.portal_ativo?
    assert aluno.reload.portal_account.active?
    assert_equal "alerrandro vitor da s sales", aluno.portal_account.login_normalizado
    assert_equal true, BCrypt::Password.new(aluno.portal_account.password_digest) == "sales"

    post aluno_entrar_path, params: { nome: "ALERRANDRO VITOR DA S. SALES", senha: "sales" }
    assert_redirected_to aluno_trocar_senha_path
  end

  test "atualizar acessos cria a conta de um nome unico que divide o sobrenome" do
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    joao = criar_aluno(@professor, "João Silva", @sala)
    maria = criar_aluno(@professor, "MARIA GABRIELA DA SILVA CUNHA", @sala)
    apagar_conta(joao)
    apagar_conta(maria)
    @sala.update!(portal_ativo: true)

    post ativar_portal_classroom_path(@sala)
    assert_redirected_to classroom_path(@sala)
    follow_redirect!
    assert_includes response.body, "Acessos atualizados. 2 contas criadas."

    maria.reload
    assert maria.portal_account.active?
    assert_equal "maria gabriela da silva cunha", maria.portal_account.login_normalizado

    post aluno_entrar_path, params: { nome: "MARIA GABRIELA DA SILVA CUNHA", senha: "cunha" }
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

  def apagar_conta(aluno)
    aluno.reload
    conta_id = aluno.portal_account_id
    aluno.update_columns(portal_account_id: nil, portal_link_method: nil)
    return if conta_id.blank? || Student.where(portal_account_id: conta_id).exists?

    PortalAccount.find(conta_id).destroy!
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
