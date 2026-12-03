require "test_helper"

class Aluno::NotasOficiaisTest < ActionDispatch::IntegrationTest
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    Aluno::SessionsController::LIMITE_DE_LOGIN.clear
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "portal-notas-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: serie,
      course: curso,
      active: true
    )
    @aluno = @professor.students.create!(name: "Maria José da Silva")
    Enrollment.create!(
      professor: @professor,
      student: @aluno,
      classroom: @sala,
      enrolled_on: Date.current,
      status: "active"
    )
    @aluno.portal_account.update!(active: true, bloqueado: false)
    @sala.update!(portal_ativo: true)
  end

  test "mostra a oficial e volta para a calculada quando nao ha nota do SIAGE" do
    aula = @professor.lessons.create!(classroom: @sala, course: @sala.course, lesson_date: Date.current, theme: "Prova")
    visivel = Activity.create!(
      lesson: aula, title: "Prova visível", activity_type: "Prova",
      due_date: Date.current, bimester: 3, weight: 1, visible_to_students: true
    )
    Activity.create!(
      lesson: aula, title: "Atividade escondida", activity_type: "Lista de exercícios",
      due_date: Date.current, bimester: 3, weight: 1, visible_to_students: false
    )
    ActivitySubmission.create!(activity: visivel, student: @aluno, professor: @professor, score: 8)
    OfficialGrade.create!(
      student: @aluno,
      classroom: @sala,
      course: @sala.course,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      bimester: 3,
      unit1_score: 5,
      unit1_recovery: 6,
      unit2_score: 5,
      unit3_score: 5,
      global_recovery: 4,
      period_average: 5,
      source: "siage",
      imported_at: Time.current,
      imported_by_professor: @professor
    )

    entrar
    assert_includes response.body, "Oficial (SIAGE)"
    assert_includes response.body, "5,0"
    assert_includes response.body, "REC/REP 6,0"
    assert_includes response.body, "REC GLOBAL"
    assert_includes response.body, "Notas do caderno"
    assert_includes response.body, "Prova visível"
    assert_not_includes response.body, "Atividade escondida"
    assert_includes response.body, "Faltam 1,0 pontos"
    assert_includes response.body, "Média parcial"

    OfficialGrade.delete_all
    get aluno_root_path
    assert_includes response.body, "8,0"
    assert_not_includes response.body, "Oficial (SIAGE)"
    assert_not_includes response.body, "Faltam"
  end

  private

  def entrar
    post aluno_entrar_path, params: { nome: "Maria José da Silva", senha: "silva" }
    assert_redirected_to aluno_trocar_senha_path
    patch aluno_trocar_senha_path, params: { senha: "segredo1", senha_confirmacao: "segredo1" }
    follow_redirect!
    assert_response :success
  end
end