require "test_helper"

class PortalAccounts::VincularTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "senha inicial ignora particula e acento" do
    assert_equal "silva", PortalAccounts::Nome.senha_inicial("Maria José da Silva")
    assert_equal "alves", PortalAccounts::Nome.senha_inicial("Pedro Alves Júnior")
  end

  test "mesma turma do SIAGE e o mesmo nome viram uma conta" do
    ana = criar_aluno("Ana", "Maria José da Silva", turma_id: "turma-1")
    bruno = criar_aluno("Bruno", "Maria Jose da Silva", turma_id: "turma-1")

    assert_equal ana.reload.portal_account_id, bruno.reload.portal_account_id
    assert_equal "siage_turma", ana.portal_link_method
    assert_equal "siage_turma", bruno.portal_link_method
    assert_equal 1, PortalAccount.where(id: ana.portal_account_id).count
    assert_equal false, ana.portal_account.active
  end

  test "acento e maiuscula diferentes ainda vinculam" do
    ana = criar_aluno("Ana", "MARIA JOSÉ DA SILVA", turma_id: "turma-caixa")
    bruno = criar_aluno("Bruno", "maria jose da silva", turma_id: "turma-caixa")

    assert_equal ana.reload.portal_account_id, bruno.reload.portal_account_id
    assert_equal "siage_turma", ana.portal_link_method
  end

  test "nome incompleto fica pendente e sobrenome em comum ganha conta" do
    ana = criar_aluno("Ana", "Maria Silva", turma_id: "turma-2")
    bruno = criar_aluno("Bruno", "Maria Silva Santos", turma_id: "turma-2")
    carla = criar_aluno("Carla", "João Silva", turma_id: "turma-silva")
    diego = criar_aluno("Diego", "Maria Gabriela da Silva Cunha", turma_id: "turma-silva")

    assert_nil ana.reload.portal_account_id
    assert_nil bruno.reload.portal_account_id
    assert carla.reload.portal_account.active? == false
    assert_equal "joao silva", carla.portal_account.login_normalizado
    assert diego.reload.portal_account.present?
    assert_equal "maria gabriela da silva cunha", diego.portal_account.login_normalizado
    assert_equal true, BCrypt::Password.new(diego.portal_account.password_digest) == "cunha"
  end

  test "dois homonimos na mesma turma do mesmo professor ficam pendentes" do
    professor = criar_professor("Ana", "Escola Estadual Modelo")
    primeiro = montar_aluno(professor, "João Pedro Lima", turma_id: "turma-3")
    segundo = montar_aluno(professor, "João Pedro Lima", turma_id: "turma-3", sala: primeiro.enrollments.first.classroom)

    PortalAccounts::Vincular.todos!
    assert_nil primeiro.reload.portal_account_id
    assert_nil segundo.reload.portal_account_id
  end

  test "sem SIAGE vincula por escola serie turma e ano" do
    ana = criar_aluno("Ana", "Carla Souza", turma_id: nil)
    bruno = criar_aluno("Bruno", "Carla Souza", turma_id: nil)

    assert_equal ana.reload.portal_account_id, bruno.reload.portal_account_id
    assert_equal "nome_turma", ana.portal_link_method
  end

  test "troca de ano letivo reaproveita a conta da mesma escola" do
    ana = criar_aluno("Ana", "Carla Souza Dias", turma_id: nil, ano: 2025, sala_nome: "1ª A")
    bruno = criar_aluno("Bruno", "Carla Souza Dias", turma_id: nil, ano: 2026, sala_nome: "2ª A")

    assert_equal ana.reload.portal_account_id, bruno.reload.portal_account_id
    assert_equal "nome_escola", bruno.portal_link_method
  end

  test "mesmo ano em turmas diferentes nao junta homonimos" do
    ana = criar_aluno("Ana", "Lucas Ferreira", turma_id: nil, sala_nome: "2ª A")
    bruno = criar_aluno("Bruno", "Lucas Ferreira", turma_id: nil, sala_nome: "2ª B")

    assert_not_equal ana.reload.portal_account_id, bruno.reload.portal_account_id
  end

  test "escola com nome diferente nao vincula" do
    ana = criar_aluno("Ana", "Helena Dias", turma_id: nil)
    bruno = montar_aluno(criar_professor("Bruno", "Colegio Estadual Centro"), "Helena Dias", turma_id: nil)

    assert ana.reload.portal_account_id
    assert bruno.reload.portal_account_id
    assert_not_equal ana.portal_account_id, bruno.portal_account_id
  end

  test "vinculo manual nao e desfeito" do
    ana = criar_aluno("Ana", "Paula Nunes", turma_id: "turma-manual")
    conta = PortalAccounts::Vincular.criar_manual!(ana)
    bruno = criar_aluno("Bruno", "Paula Nunes", turma_id: "turma-manual")
    total = PortalAccount.count
    2.times { PortalAccounts::Vincular.todos! }

    assert_equal total, PortalAccount.count
    assert_equal conta.id, ana.reload.portal_account_id
    assert_equal "manual", ana.portal_link_method
    assert_equal conta.id, bruno.reload.portal_account_id
  end

  test "vincular todos nao ativa conta nem turma e pode repetir" do
    aluno = criar_aluno("Ana", "Rita Gomes", turma_id: "turma-rita-inativa")
    sala = aluno.enrollments.first.classroom
    assert_not sala.portal_ativo?
    assert_not aluno.reload.portal_account.active?

    total = PortalAccount.count
    2.times { PortalAccounts::Vincular.todos! }

    assert_equal total, PortalAccount.count
    assert_not aluno.reload.portal_account.active?
    assert aluno.portal_account.must_change_password?
    assert_not sala.reload.portal_ativo?
  end

  test "nenhuma rotina automatica liga o portal da turma" do
    aluno = criar_aluno("Ana", "Helena Prado", turma_id: "turma-portal-off")
    sala = aluno.enrollments.first.classroom
    assert_not sala.portal_ativo?

    PortalAccounts::Vincular.para_turma!(sala)
    PortalAccounts::Vincular.todos!
    require "rake"
    Rails.application.load_tasks unless Rake::Task.task_defined?("maestro:portal:vincular_alunos")
    Rake::Task["maestro:portal:vincular_alunos"].reenable
    Rake::Task["maestro:portal:vincular_alunos"].invoke

    assert_not sala.reload.portal_ativo?
    assert_equal 0, Classroom.where(portal_ativo: true).count
    assert_not aluno.reload.portal_account.active?

    raiz = Rails.root.to_s
    arquivos = Dir[Rails.root.join("{app,lib,bin,db}/**/*.{rb,rake,sh}")]
    escritores = arquivos.filter_map do |caminho|
      grava = File.readlines(caminho).any? { |linha| linha.match?(/portal_ativo:\s*true|portal_ativo\s*=\s*true/) && !linha.match?(/\bwhere\b/) }
      relacao(caminho, raiz) if grava
    end
    chamadas = arquivos.filter_map { |caminho| relacao(caminho, raiz) if File.read(caminho).include?("liberar_turma!") }
    assert_equal [ "app/services/portal_accounts/acesso.rb" ], escritores.sort
    assert_equal [ "app/controllers/classrooms_controller.rb", "app/services/portal_accounts/acesso.rb" ], chamadas.sort
  end

  test "a build vincula depois da migracao e segue se o vinculo falhar" do
    script = Rails.root.join("bin/render-build.sh").read
    prepare = script.index("db:prepare")
    vinculo = script.index("maestro:portal:vincular_alunos")
    assert prepare
    assert vinculo
    assert_operator prepare, :<, vinculo
    assert_match(/if ! bin\/rails maestro:portal:vincular_alunos; then/, script)
    assert_match(/O deploy segue sem ele/, script)
    assert_not_includes script, "liberar_turma"
    assert_not_includes script, "portal_ativo"
    assert system("bash", "-c", "set -o errexit; false || echo aviso >&2")
  end

  test "rodar o vinculo duas vezes nao cria contas novas" do
    ana = criar_aluno("Ana", "Rita Gomes", turma_id: "turma-rita")
    bruno = criar_aluno("Bruno", "Rita Gomes", turma_id: "turma-rita")
    assert_equal ana.reload.portal_account_id, bruno.reload.portal_account_id

    total = PortalAccount.count
    2.times { PortalAccounts::Vincular.todos! }

    assert_equal total, PortalAccount.count
    assert_equal ana.portal_account_id, ana.reload.portal_account_id
    assert_equal "siage_turma", ana.portal_link_method
  end

  private

  def relacao(caminho, raiz)
    caminho.delete_prefix("#{raiz}/")
  end

  def criar_professor(nome, escola)
    professor = Professor.create!(
      name: nome,
      email: "#{nome.parameterize}-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: professor, name: escola)
    professor
  end

  def criar_aluno(professor_nome, aluno_nome, turma_id:, ano: Date.current.year, sala_nome: "2ª A")
    professor = criar_professor(professor_nome, "Escola Estadual Modelo")
    montar_aluno(professor, aluno_nome, turma_id: turma_id, ano: ano, sala_nome: sala_nome)
  end

  def montar_aluno(professor, aluno_nome, turma_id:, ano: Date.current.year, sala_nome: "2ª A", sala: nil)
    grade = professor.grade_levels.find_or_create_by!(name: "2º ano") { |serie| serie.active = true }
    curso = professor.courses.find_or_create_by!(name: "Matemática") do |course|
      course.knowledge_area = "matematica"
      course.active = true
    end
    sala ||= professor.classrooms.create!(
      name: sala_nome,
      school_year: ano,
      grade_level: grade,
      course: curso,
      active: true
    )
    aluno = professor.students.create!(name: aluno_nome)
    Enrollment.create!(
      professor: professor,
      student: aluno,
      classroom: sala,
      enrolled_on: Date.current,
      status: "active"
    )
    if turma_id.present? && !professor.siage_classroom_bindings.exists?(siage_turma_id: turma_id)
      professor.siage_classroom_bindings.create!(
        classroom: sala,
        course: curso,
        siage_turma_id: turma_id,
        turma_name: sala.name,
        componente: "Matemática"
      )
    end
    aluno
  end
end
