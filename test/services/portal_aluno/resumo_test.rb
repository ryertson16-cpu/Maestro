require "test_helper"

class PortalAluno::ResumoTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "resumo-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    School.create!(professor: @professor, name: "Escola Estadual Modelo")
    @serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    @curso = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: Date.current.year,
      grade_level: @serie,
      course: @curso,
      active: true,
      portal_ativo: true
    )
    @aluno = @professor.students.create!(name: "Maria José da Silva")
    @matricula = Enrollment.create!(
      professor: @professor,
      student: @aluno,
      classroom: @sala,
      enrolled_on: Date.current,
      status: "active"
    )
    @conta = @aluno.reload.portal_account
    @conta.update!(active: true)
  end

  test "faltas de 20 por cento alertam e falta justificada nao entra" do
    4.times { |indice| chamada(indice + 1, "present") }
    chamada(5, "absent", notes: "segredo da chamada")

    frequencia = PortalAluno::Resumo.call(@conta)[:frequencias].first

    assert_equal 5, frequencia[:foto][:total]
    assert_equal 1, frequencia[:foto][:absent]
    assert_equal Attendance::Frequency.percentage(@matricula.attendance_records), frequencia[:foto][:percentage]
    assert_equal "amarelo", frequencia[:alerta]

    chamada(6, "justified")
    frequencia = PortalAluno::Resumo.call(@conta)[:frequencias].first

    assert_equal 1, frequencia[:foto][:absent]
    assert_equal 1, frequencia[:foto][:justified]
    assert_nil frequencia[:alerta]
    assert_equal [ Date.current - 5 ], frequencia[:recentes].map(&:attendance_date)
  end

  test "faltas de 25 por cento ou mais ficam vermelhas" do
    3.times { |indice| chamada(indice + 1, "present") }
    2.times { |indice| chamada(indice + 4, "absent") }

    assert_equal "vermelho", PortalAluno::Resumo.call(@conta)[:frequencias].first[:alerta]
  end

  test "media do boletim inclui atividade oculta e a lista nao" do
    BimesterSetting.create!(classroom: @sala, bimester: 1, minimum_score: 6)
    criar_atividade("Lista", Date.current + 2, score: 4, weight: 1)
    criar_atividade("Prova", Date.current + 10, score: 8, weight: 1, type: "Prova")
    oculta = criar_atividade("Oculta", Date.current + 3, score: 0, weight: 1)
    oculta.update!(visible_to_students: false)
    RecoveryGrade.create!(student: @aluno, classroom: @sala, professor: @professor, bimester: 1, score: 9, notes: "parecer interno")

    resumo = PortalAluno::Resumo.call(@conta)
    bimestre = resumo[:notas].first[:bimestres].first
    titulos = (resumo[:a_fazer] + resumo[:atrasadas] + resumo[:aguardando] + resumo[:nao_realizadas] + resumo[:entregues])
               .map { |item| item[:atividade].title }

    assert_equal BigDecimal("4.0"), bimestre[:media]
    assert_equal BigDecimal("9.0"), bimestre[:final]
    assert_equal false, bimestre[:abaixo]
    assert_equal :em_andamento, resumo[:notas].first[:resultado]
    assert_not_includes titulos, "Oculta"
  end

  test "os quatro bimestres definem aprovado ou a nota da recuperacao" do
    [ 5.0, 5.0, 5.0, 5.0 ].each_with_index { |media, indice| nota_oficial(indice + 1, media) }

    item = PortalAluno::Resumo.call(@conta)[:notas].first

    assert_equal :recuperacao, item[:resultado]
    assert_equal BigDecimal("5.0"), item[:media_parcial]
    assert_equal BigDecimal("5.0"), item[:nota_recuperacao]

    OfficialGrade.where(student: @aluno).delete_all
    [ 7, 6, 6, 6 ].each_with_index { |media, indice| nota_oficial(indice + 1, media) }
    assert_equal :aprovado, PortalAluno::Resumo.call(@conta)[:notas].first[:resultado]

    OfficialGrade.where(student: @aluno).delete_all
    [ 1, 1, 1, 1 ].each_with_index { |media, indice| nota_oficial(indice + 1, media) }
    assert_equal :reprovado, PortalAluno::Resumo.call(@conta)[:notas].first[:resultado]
  end

  test "nota sem entrega entra como avaliada e prova sem nota nao fica atrasada" do
    visto = criar_atividade("Visto no caderno", Date.current - 3)
    ActivitySubmission.create!(activity: visto, student: @aluno, professor: @professor, score: 0)
    criar_atividade("Prova mensal", Date.current - 2, type: "Prova")
    falta = criar_atividade("Prova final", Date.current - 1, type: "Prova")
    ActivitySubmission.create!(activity: falta, student: @aluno, professor: @professor, missed_exam: true)

    resumo = PortalAluno::Resumo.call(@conta)

    assert_equal [ "Visto no caderno" ], resumo[:nao_entregues].map { |item| item[:atividade].title }
    assert_nil resumo[:nao_entregues].first[:entrega].submitted_on
    assert_equal 0, resumo[:nao_entregues].first[:entrega].score.to_d
    assert_empty resumo[:entregues]
    assert_equal [ "Prova mensal" ], resumo[:aguardando].map { |item| item[:atividade].title }
    assert_equal [ "Prova final" ], resumo[:nao_realizadas].map { |item| item[:atividade].title }
    assert_empty resumo[:atrasadas]
  end

  test "separa atividades e o calendario de 30 dias" do
    criar_atividade("Para fazer", Date.current + 2)
    criar_atividade("Atrasada", Date.current - 2)
    entregue = criar_atividade("Entregue", Date.current - 1, type: "Trabalho em grupo")
    ActivitySubmission.create!(
      activity: entregue,
      student: @aluno,
      professor: @professor,
      submitted_on: Date.current,
      score: 7,
      feedback: "Bom trabalho"
    )
    criar_atividade("Longe", Date.current + 40, type: "Prova")
    fechada = @professor.classrooms.create!(
      name: "3ª A",
      school_year: Date.current.year,
      grade_level: @serie,
      course: @curso,
      active: true,
      portal_ativo: false
    )
    outra = Enrollment.create!(professor: @professor, student: @aluno, classroom: fechada, enrolled_on: Date.current, status: "active")
    aula = @professor.lessons.create!(classroom: fechada, course: @curso, lesson_date: Date.current, theme: "Fora")
    Activity.create!(lesson: aula, title: "Fora do portal", activity_type: "Prova", due_date: Date.current + 1, bimester: 1, weight: 1, visible_to_students: true)
    AttendanceRecord.create!(professor: @professor, enrollment: outra, attendance_date: Date.current, status: "absent")

    resumo = PortalAluno::Resumo.call(@conta)

    assert_equal [ "Para fazer", "Longe" ], resumo[:a_fazer].map { |item| item[:atividade].title }
    assert_equal [ "Atrasada" ], resumo[:atrasadas].map { |item| item[:atividade].title }
    assert_equal [ "Entregue" ], resumo[:entregues].map { |item| item[:atividade].title }
    assert_equal "Bom trabalho", resumo[:entregues].first[:entrega].feedback
    titulos = resumo[:calendario].map { |item| item[:atividade].title }
    assert_includes titulos, "Para fazer"
    assert_not_includes titulos, "Longe"
    assert_not_includes titulos, "Fora do portal"
    assert_equal [ @sala.id ], resumo[:frequencias].map { |item| item[:matricula].classroom_id }
  end

  test "calcula quantas faltas ainda cabem e mostra o tema da aula" do
    4.times { |indice| chamada(indice + 1, "present") }
    chamada(5, "absent")
    @professor.lessons.create!(classroom: @sala, course: @curso, lesson_date: Date.current - 5, theme: "Ácidos e bases")

    frequencia = PortalAluno::Resumo.call(@conta)[:frequencias].first

    assert_equal 0, frequencia[:margem]
    assert_equal "Ácidos e bases", frequencia[:ocorrencias].first[:tema]

    placeholder = @professor.lessons.create!(
      classroom: @sala, course: @curso, lesson_date: Date.current - 4, theme: "Aula de Química"
    )
    real = @professor.lessons.create!(
      classroom: @sala, course: @curso, lesson_date: Date.current - 4, theme: "Ligações químicas"
    )
    AttendanceRecord.create!(
      professor: @professor, enrollment: @matricula, attendance_date: Date.current - 4,
      status: "absent", lesson: real
    )
    AttendanceRecord.create!(
      professor: @professor, enrollment: @matricula, attendance_date: Date.current - 3,
      status: "late", lesson: placeholder
    )
    frequencia = PortalAluno::Resumo.call(@conta)[:frequencias].first
    por_data = frequencia[:ocorrencias].index_by { |item| item[:registro].attendance_date }

    assert_equal "Ligações químicas", por_data[Date.current - 4][:tema]
    assert_nil por_data[Date.current - 3][:tema]

    2.times { |indice| chamada(indice + 6, "absent") }
    frequencia = PortalAluno::Resumo.call(@conta)[:frequencias].first

    assert frequencia[:margem].negative?
  end

  test "o aluno ve a atividade adaptada no lugar da versao da turma" do
    turma = criar_atividade("Prova da turma", Date.current + 3, type: "Prova")
    adaptada = Activity.new(
      lesson: turma.lesson,
      parent_activity: turma,
      title: "Prova adaptada",
      activity_type: "Prova",
      due_date: Date.current + 3,
      bimester: 1,
      weight: 1,
      visible_to_students: true,
      adapted: true,
      adaptation_kind: "reduced",
      grade_mode: "replaces"
    )
    adaptada.activity_recipients.build(student: @aluno)
    adaptada.save!

    titulos = PortalAluno::Resumo.call(@conta).values_at(:a_fazer, :atrasadas, :aguardando, :nao_realizadas, :nao_entregues, :entregues)
                                  .flatten.map { |item| item[:atividade].title }

    assert_includes titulos, "Prova adaptada"
    assert_not_includes titulos, "Prova da turma"
  end

  test "turma sem course usa o componente e cai em Disciplina quando nao ha nome" do
    componente = SchoolCourse.create!(professor: @professor, name: "Ciências da Natureza", active: true)
    CourseDiscipline.create!(school_course: componente, course: @curso, position: 1)
    sala = @professor.classrooms.create!(
      name: "2ª G",
      school_year: Date.current.year,
      grade_level: @serie,
      school_course: componente,
      active: true,
      portal_ativo: true
    )
    assert_nil sala.course

    aluno = @professor.students.create!(name: "João Sem Curso Silva")
    Enrollment.create!(professor: @professor, student: aluno, classroom: sala, enrolled_on: Date.current, status: "active")
    aluno.portal_account.update!(active: true)
    aula = @professor.lessons.create!(classroom: sala, lesson_date: Date.current + 2, theme: "Ácidos")
    Activity.create!(
      lesson: aula,
      title: "Prova sem course",
      activity_type: "Prova",
      due_date: Date.current + 2,
      bimester: 1,
      weight: 1,
      visible_to_students: true
    )

    resumo = PortalAluno::Resumo.call(aluno.portal_account)

    assert_equal "Química", resumo[:agenda][:prazos].first[:disciplina]
    assert_equal "Química", resumo[:agenda][:aulas].first[:disciplina]
    assert_includes PortalAluno::Agenda.ics(resumo), "Prova sem course · Química"

    sala.update!(school_course: nil)
    resumo = PortalAluno::Resumo.call(aluno.portal_account)

    assert_equal "Disciplina", resumo[:agenda][:prazos].first[:disciplina]
    assert_equal "Disciplina", resumo[:agenda][:aulas].first[:disciplina]
    assert_includes PortalAluno::Agenda.ics(resumo), "Prova sem course · Disciplina"
  end

  test "a agenda ics leva so titulo disciplina e data" do
    criar_atividade("Prova de ácidos", Date.current + 2, type: "Prova")

    ics = PortalAluno::Agenda.ics(PortalAluno::Resumo.call(@conta))

    assert_includes ics, "SUMMARY:Prova de ácidos · Química"
    assert_includes ics, (Date.current + 2).strftime("%Y%m%d")
    assert_not_includes ics, @aluno.name
    assert_not_includes ics, "Escola Estadual"
  end

  private

  def nota_oficial(bimestre, media)
    OfficialGrade.create!(
      student: @aluno,
      classroom: @sala,
      course: @curso,
      imported_by_professor: @professor,
      bimester: bimestre,
      disciplina: "Química",
      disciplina_key: OfficialGrade.chave("Química"),
      period_average: media,
      source: "siage",
      imported_at: Time.current
    )
  end

  def chamada(dias_atras, status, notes: nil)
    AttendanceRecord.create!(
      professor: @professor,
      enrollment: @matricula,
      attendance_date: Date.current - dias_atras,
      status: status,
      notes: notes
    )
  end

  def criar_atividade(titulo, prazo, score: nil, weight: 1, type: "Lista de exercícios")
    aula = @professor.lessons.create!(
      classroom: @sala,
      course: @curso,
      lesson_date: prazo,
      theme: titulo
    )
    atividade = Activity.create!(
      lesson: aula,
      title: titulo,
      activity_type: type,
      due_date: prazo,
      bimester: 1,
      weight: weight,
      visible_to_students: true
    )
    if score
      ActivitySubmission.create!(
        activity: atividade,
        student: @aluno,
        professor: @professor,
        score: score,
        submitted_on: prazo
      )
    end
    atividade
  end
end
