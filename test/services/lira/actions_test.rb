require "test_helper"

class Lira::ActionsTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "acao-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @student = @professor.students.create!(name: "MARIA GABRIELA")
    @enrollment = Enrollment.create!(
      professor: @professor,
      student: @student,
      classroom: @classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
  end

  test "marcar falta so grava depois de confirmar" do
    proposta = Lira::Actions.propose(@professor, "marcar falta de Maria Gabriela no 6º tempo")

    assert proposta.action.pending?
    assert_equal 0, AttendanceRecord.where(enrollment: @enrollment).count

    Lira::Actions.confirm!(proposta.action)

    registro = AttendanceRecord.find_by!(enrollment: @enrollment)
    assert_equal "absent", registro.status
    assert_equal "confirmed", proposta.action.reload.status
    assert AuditEvent.exists?(professor: @professor, action: "confirmou_acao")
  end

  test "confirmar de novo nao cria outra falta" do
    proposta = Lira::Actions.propose(@professor, "marcar falta de Maria Gabriela no 6º tempo")
    Lira::Actions.confirm!(proposta.action)
    Lira::Actions.confirm!(proposta.action.reload)

    assert_equal 1, AttendanceRecord.where(enrollment: @enrollment).count
  end

  test "reenviar falhas da turma fica pendente ate confirmar" do
    proposta = Lira::Actions.propose(@professor, "reenviar as falhas da 2ª F")

    assert_equal "reenviar_falhas", proposta.action.tool
    assert_equal @classroom.id, proposta.action.payload["classroom_id"]
    assert proposta.action.pending?
  end
end
