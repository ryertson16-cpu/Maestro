require "test_helper"

class Portal::ResumoSemanalTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    ActionMailer::Base.deliveries.clear
    @professor = Professor.create!(
      name: "Ana",
      email: "resumo-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: grade,
      active: true,
      portal_ativo: true
    )
    @conta = PortalAccount.create!(
      full_name: "MARIA GABRIELA",
      login_normalizado: "maria-gabriela-#{SecureRandom.hex(2)}",
      password: "segredo1",
      active: true
    )
    @student = @professor.students.create!(name: "MARIA GABRIELA", portal_account: @conta)
    @enrollment = Enrollment.create!(
      professor: @professor,
      student: @student,
      classroom: @classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
    @responsavel = Responsavel.create!(
      nome: "Joana Silva",
      cpf: "52998224725",
      email: "joana-#{SecureRandom.hex(2)}@maestro.test",
      password: "segredo1",
      email_resumo: true
    )
    ResponsavelAluno.create!(responsavel: @responsavel, portal_account: @conta, parentesco: "mãe")
    @lesson = @professor.lessons.create!(
      classroom: @classroom,
      lesson_date: Date.new(2026, 12, 2),
      theme: "Célula"
    )
    @activity = @lesson.activities.create!(
      title: "Lista de organelas",
      activity_type: "Lista de exercícios",
      due_date: Date.new(2026, 12, 4),
      bimester: 4,
      weight: 1,
      maximum_score: 10
    )
  end

  test "na segunda o responsavel recebe faltas entregas e notas sem a observacao" do
    AttendanceRecord.create!(
      professor: @professor,
      enrollment: @enrollment,
      attendance_date: Date.new(2026, 12, 3),
      status: "absent",
      notes: "segredo da chamada"
    )
    entrega = @activity.activity_submissions.create!(
      professor: @professor,
      student: @student,
      score: 8
    )
    entrega.update_columns(updated_at: Time.zone.local(2026, 12, 4, 10), created_at: Time.zone.local(2026, 12, 4, 10))

    segunda = Date.new(2026, 12, 7)
    Portal::ResumoSemanal.deliver!(on: segunda)
    Portal::ResumoSemanal.deliver!(on: segunda)
    Portal::ResumoSemanal.deliver!(on: segunda + 1.day)

    assert_equal 1, ActionMailer::Base.deliveries.size
    corpo = ActionMailer::Base.deliveries.last.text_part.body.to_s
    assert_includes corpo, "MARIA GABRIELA"
    assert_includes corpo, "Faltas"
    assert_includes corpo, "Lista de organelas"
    assert_includes corpo, "8"
    assert_not_includes corpo, "segredo da chamada"
  end

  test "o portal avisa um dia antes do prazo" do
    avisos = Portal::Avisos.prazos(@conta, on: Date.new(2026, 12, 3))

    assert_equal [ "Lista de organelas" ], avisos.map(&:title)
  end
end
