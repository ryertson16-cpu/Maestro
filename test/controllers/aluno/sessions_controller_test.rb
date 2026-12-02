require "test_helper"

class Aluno::SessionsControllerTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "portal-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    @outro = Professor.create!(
      name: "Bruno Lima",
      email: "portal-b-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @outro, name: "Escola Estadual Modelo")
  end

  test "entra com acento troca a senha e ve as duas disciplinas" do
    grade = serie(@professor)
    sala_a = sala(@professor, grade, "2ª A")
    maria = aluno(@professor, "Maria José da Silva", sala_a)
    sala_b = sala(@outro, serie(@outro), "2ª A")
    aluno(@outro, "Maria Jose da Silva", sala_b)
    CouncilNote.create!(
      professor: @professor,
      student: maria,
      classroom: sala_a,
      bimester: 1,
      body: "observacao interna que o aluno nao ve"
    )
    liberar(maria)

    post aluno_entrar_path, params: { nome: "maria jose da silva", senha: "silva" }
    assert_redirected_to aluno_trocar_senha_path

    get aluno_root_path
    assert_redirected_to aluno_trocar_senha_path

    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    assert_redirected_to aluno_root_path
    follow_redirect!
    assert_response :success
    assert_includes response.body, "2ª A"
    assert_includes response.body, "Ana Souza"
    assert_includes response.body, "Bruno Lima"
    assert_not_includes response.body, "observacao interna que o aluno nao ve"
  end

  test "so ve a disciplina do professor que ativou o portal" do
    sala_a = sala(@professor, serie(@professor), "2ª A", disciplina: "Matemática")
    maria = aluno(@professor, "Maria José da Silva", sala_a)
    sala_b = sala(@outro, serie(@outro), "2ª A", disciplina: "História")
    aluno(@outro, "Maria Jose da Silva", sala_b)
    liberar(maria)
    sala_b.reload.update!(portal_ativo: false)

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    assert_redirected_to aluno_trocar_senha_path
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
    assert_includes response.body, "Matemática"
    assert_includes response.body, "Ana Souza"
    assert_not_includes response.body, "História"
    assert_not_includes response.body, "Bruno Lima"

    sala_a.reload.update!(portal_ativo: false)
    get aluno_root_path
    assert_redirected_to aluno_entrar_path

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "segredo1" }
    assert_response :unprocessable_entity
    assert_includes response.body, "Nome ou senha incorretos."
  end

  test "homonimo escolhe a escola e nao ve o outro aluno" do
    grade = serie(@professor)
    aluno(@professor, "João Pedro Lima", sala(@professor, grade, "2ª A"))
    escola_b = School.find_by!(professor: @outro)
    escola_b.update!(name: "Instituto Tecnico Centro")
    outro_aluno = aluno(@outro, "João Pedro Lima", sala(@outro, serie(@outro), "3ª B"))
    liberar(Student.find_by!(professor: @professor, name: "João Pedro Lima"), outro_aluno)

    post aluno_entrar_path, params: { nome: "João Pedro Lima", senha: "lima" }
    assert_response :unprocessable_entity
    assert_includes response.body, "Escola Estadual Modelo"
    assert_includes response.body, "Instituto Tecnico Centro"

    post aluno_entrar_path, params: {
      nome: "João Pedro Lima",
      senha: "lima",
      escola: PortalAccounts::Nome.school_key("Escola Estadual Modelo"),
      turma: PortalAccounts::Nome.chave_turma(Classroom.find_by!(professor: @professor, name: "2ª A"))
    }
    assert_redirected_to aluno_trocar_senha_path
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    get aluno_root_path
    assert_includes response.body, "2ª A"
    assert_not_includes response.body, "3ª B"
  end

  test "troca a senha sai e entra com a senha nova" do
    maria = aluno(@professor, "Maria José da Silva", sala(@professor, serie(@professor), "2ª A"))
    liberar(maria)

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    assert_redirected_to aluno_trocar_senha_path
    patch aluno_trocar_senha_path, params: { senha: "TesteMaestro2026", senha_confirmacao: "TesteMaestro2026" }
    assert_redirected_to aluno_root_path
    assert_equal false, maria.reload.portal_account.must_change_password?
    assert_equal true, maria.portal_account.authenticate("TesteMaestro2026").present?

    delete aluno_sair_path
    assert_redirected_to aluno_entrar_path
    assert_nil session[:portal_account_id]

    post aluno_entrar_path, params: { nome: "maria jose da silva", senha: "TesteMaestro2026" }
    assert_redirected_to aluno_root_path
    follow_redirect!
    assert_includes response.body, "Maria José da Silva"
  end

  test "senha recusada nao volta preenchida no formulario" do
    maria = aluno(@professor, "Maria José da Silva", sala(@professor, serie(@professor), "2ª A"))
    liberar(maria)

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silvaerrada" }
    assert_response :unprocessable_entity
    assert_not_includes response.body, "silvaerrada"
  end

  test "painel mostra a disciplina vinculada ao curso da escola" do
    sala = sala(@professor, serie(@professor), "2ª F")
    sala.update!(course: nil)
    curso = SchoolCourse.create!(professor: @professor, name: "Técnico em Agroecologia", active: true)
    quimica = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    CourseDiscipline.create!(school_course: curso, course: quimica, position: 0)
    sala.update!(school_course: curso)
    maria = aluno(@professor, "Maria José da Silva", sala)
    liberar(maria)

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
    assert_includes response.body, "Química"
    assert_not_includes response.body, "Disciplina da turma"
  end

  test "painel mostra frequencia notas atividades e calendario sem anotacoes internas" do
    sala = sala(@professor, serie(@professor), "2ª F", disciplina: "Química")
    maria = aluno(@professor, "Maria José da Silva", sala)
    liberar(maria)
    matricula = maria.enrollments.first
    4.times do |indice|
      AttendanceRecord.create!(
        professor: @professor,
        enrollment: matricula,
        attendance_date: Date.current - (indice + 1),
        status: "present"
      )
    end
    AttendanceRecord.create!(
      professor: @professor,
      enrollment: matricula,
      attendance_date: Date.current - 5,
      status: "absent",
      notes: "segredo da chamada"
    )
    aula = @professor.lessons.create!(classroom: sala, course: sala.course, lesson_date: Date.current, theme: "Prova")
    Activity.create!(
      lesson: aula,
      title: "Prova de Química",
      activity_type: "Prova",
      due_date: Date.current + 5,
      bimester: 1,
      weight: 1,
      visible_to_students: true
    )
    oculta = @professor.lessons.create!(classroom: sala, course: sala.course, lesson_date: Date.current - 1, theme: "Oculta")
    Activity.create!(
      lesson: oculta,
      title: "Atividade escondida",
      activity_type: "Lista de exercícios",
      due_date: Date.current + 1,
      bimester: 1,
      weight: 1,
      visible_to_students: false
    )
    visto = @professor.lessons.create!(classroom: sala, course: sala.course, lesson_date: Date.current - 2, theme: "Visto")
    visto_atividade = Activity.create!(
      lesson: visto,
      title: "Visto no caderno",
      activity_type: "Lista de exercícios",
      due_date: Date.current - 2,
      bimester: 1,
      weight: 1,
      visible_to_students: true
    )
    ActivitySubmission.create!(activity: visto_atividade, student: maria, professor: @professor, score: 0)
    CouncilNote.create!(
      professor: @professor,
      student: maria,
      classroom: sala,
      bimester: 1,
      body: "observacao interna que o aluno nao ve"
    )

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!

    assert_includes response.body, "80,0"
    assert_includes response.body, "1 falta"
    assert_not_includes response.body, "1 faltas"
    assert_includes response.body, "Visto no caderno"
    assert_includes response.body, "0,0"
    assert_includes response.body, "Não entregue — ficou com 0,0"
    assert_includes response.body, "20,0% das aulas"
    assert_includes response.body, "Prova de Química"
    assert_includes response.body, "1 A fazer"
    assert_not_includes response.body, "segredo da chamada"
    assert_not_includes response.body, "observacao interna que o aluno nao ve"
    assert_not_includes response.body, "Atividade escondida"
  end

  test "conta recem criada nao entra mesmo com a senha inicial" do
    aluno(@professor, "Maria José da Silva", sala(@professor, serie(@professor), "2ª A"))

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    assert_response :unprocessable_entity
    assert_includes response.body, "Nome ou senha incorretos."
    assert_nil session[:portal_account_id]
  end

  test "senha errada nao diz qual campo falhou" do
    maria = aluno(@professor, "Maria José da Silva", sala(@professor, serie(@professor), "2ª A"))
    liberar(maria)

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "errada" }
    assert_response :unprocessable_entity
    assert_includes response.body, "Nome ou senha incorretos."
  end

  test "bloqueia apos dez tentativas" do
    10.times do
      post aluno_entrar_path, params: { nome: "Aluno Inexistente Rate", senha: "errada" }
      assert_response :unprocessable_entity
    end

    post aluno_entrar_path, params: { nome: "Aluno Inexistente Rate", senha: "errada" }
    assert_redirected_to aluno_entrar_path
    follow_redirect!
    assert_includes response.body, "Muitas tentativas"
  end

  test "tela de entrada do professor continua no ar" do
    get new_professor_session_path
    assert_response :success
  end

  test "a entrada do aluno nao oferece lembrar de mim" do
    get aluno_entrar_path

    assert_response :success
    assert_no_match(/lembrar/i, response.body)
  end

  test "sessao expira apos duas horas sem uso" do
    entrar_como_maria

    travel_to 2.hours.from_now + 1.second do
      get aluno_root_path
      assert_redirected_to aluno_entrar_path
      follow_redirect!
      assert_includes response.body, "Sua sessão expirou."
    end
  end

  test "sessao expira no maximo em doze horas mesmo com uso" do
    inicio = Time.zone.local(2026, 6, 1, 8, 0, 0)
    travel_to inicio do
      entrar_como_maria
    end

    visto = inicio
    while visto + 90.minutes < inicio + 12.hours
      visto += 90.minutes
      travel_to visto do
        get aluno_root_path
        assert_response :success
      end
    end

    travel_to inicio + 12.hours + 1.second do
      get aluno_root_path
      assert_redirected_to aluno_entrar_path
      follow_redirect!
      assert_includes response.body, "Sua sessão expirou."
    end
  end

  test "desativar e reativar a turma invalida a sessao sem o aluno abrir a pagina" do
    sala = entrar_como_maria
    PortalAccounts::Acesso.desativar_turma!(sala)
    PortalAccounts::Acesso.liberar_turma!(sala.reload)

    get aluno_root_path
    assert_redirected_to aluno_entrar_path
    follow_redirect!
    assert_includes response.body, "Sua sessão expirou."

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "segredo1" }
    assert_redirected_to aluno_root_path
  end

  test "bloquear e desbloquear invalida a sessao antiga" do
    entrar_como_maria
    conta = PortalAccount.find(session[:portal_account_id])
    PortalAccounts::Acesso.bloquear!(conta)
    PortalAccounts::Acesso.desbloquear!(conta.reload)

    get aluno_root_path
    assert_redirected_to aluno_entrar_path
    follow_redirect!
    assert_includes response.body, "Sua sessão expirou."

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "segredo1" }
    assert_redirected_to aluno_root_path
  end

  test "resetar a senha invalida a sessao e a senha antiga" do
    entrar_como_maria
    conta = PortalAccount.find(session[:portal_account_id])
    conta.resetar_senha_inicial!

    get aluno_root_path
    assert_redirected_to aluno_entrar_path
    follow_redirect!
    assert_includes response.body, "Sua sessão expirou."

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "segredo1" }
    assert_response :unprocessable_entity

    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    assert_redirected_to aluno_trocar_senha_path
  end

  private

  def entrar_como_maria
    sala = sala(@professor, serie(@professor), "2ª F", disciplina: "Química")
    maria = aluno(@professor, "Maria José da Silva", sala)
    liberar(maria)
    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
    assert_response :success
    sala
  end

  def liberar(*alunos)
    ids = alunos.filter_map { |aluno| aluno.reload.portal_account_id }
    PortalAccount.where(id: ids).update_all(active: true, bloqueado: false)
    Classroom.joins(enrollments: :student).where(students: { portal_account_id: ids }).update_all(portal_ativo: true)
  end

  def serie(professor)
    professor.grade_levels.create!(name: "2º ano", active: true)
  end

  def sala(professor, grade, nome, disciplina: "Matemática")
    curso = professor.courses.find_or_create_by!(name: disciplina) do |course|
      course.knowledge_area = "matematica"
      course.active = true
    end
    professor.classrooms.create!(
      name: nome,
      school_year: Date.current.year,
      grade_level: grade,
      course: curso,
      active: true
    )
  end

  def aluno(professor, nome, classroom)
    student = professor.students.create!(name: nome)
    Enrollment.create!(
      professor: professor,
      student: student,
      classroom: classroom,
      enrolled_on: Date.current,
      status: "active"
    )
    if classroom.professor_id != professor.id
      return student
    end

    curso = classroom.course || professor.courses.find_by!(name: "Matemática")
    professor.siage_classroom_bindings.create!(
      classroom: classroom,
      course: curso,
      siage_turma_id: "turma-#{classroom.name.parameterize}",
      turma_name: classroom.name,
      componente: "Matemática"
    )
    student
  end
end
