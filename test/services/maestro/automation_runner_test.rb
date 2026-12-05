require "test_helper"

class MaestroAutomationRunnerTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "morning call is due after the scheduled hour" do
    rule = AutomationRule.new(
      kind: "morning_call",
      enabled: true,
      hour: 7,
      minute: 30
    )

    assert rule.due?(Time.zone.parse("2026-10-05 08:00"))
    refute rule.due?(Time.zone.parse("2026-10-05 07:00"))
  end

  test "weekly backup only runs on monday" do
    rule = AutomationRule.new(
      kind: "weekly_backup",
      enabled: true,
      hour: 16,
      minute: 0
    )

    assert rule.due?(Time.zone.parse("2026-10-05 16:30"))
    refute rule.due?(Time.zone.parse("2026-10-06 16:30"))
  end

  test "creates a backup notice once per week" do
    professor = Professor.create!(
      name: "Ana",
      email: "ana-automacao-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )

    notice = nil
    travel_to Time.zone.parse("2026-10-05 16:30") do
      Maestro::AutomationRunner.new(professor).call
      notice = professor.automation_notices.find_by(kind: "weekly_backup")
      Maestro::AutomationRunner.new(professor).call
    end

    assert_not_nil notice
    assert_equal 1, professor.automation_notices.where(kind: "weekly_backup").count
    assert_match(/servidor do Maestro/i, notice.body)
  end

  test "o mesmo monitoramento em outro dia nao cria outro aviso" do
    professor = Professor.create!(
      name: "Ana",
      email: "ana-aviso-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    rule = professor.automation_rules.create!(kind: "monitoring", hour: 12, minute: 0, enabled: true, whatsapp: false)
    snapshot = { "ids" => [ "9:2" ], "names" => { "9:2" => "Maria (2ª F)" } }
    agora = Time.zone.parse("2026-12-05 12:30")
    runner = Maestro::AutomationRunner.new(professor, now: agora)

    runner.send(:deliver_if_changed, rule: rule, snapshot: snapshot, title: "Monitoramento", url: "/monitoring") { |_delta, _previous|
      "1 aluno está em alerta de nota, atividade ou frequência."
    }
    travel_to Time.zone.parse("2026-12-06 12:30") do
      Maestro::AutomationRunner.new(professor, now: Time.current).send(
        :deliver_if_changed,
        rule: rule,
        snapshot: snapshot,
        title: "Monitoramento",
        url: "/monitoring"
      ) { |_delta, previous|
        previous.blank? ? "primeiro" : "+1 aluno entrou em alerta desde o último aviso: Caio (2ª F)."
      }
    end

    assert_equal 1, professor.automation_notices.where(kind: "monitoring").count
  end

  test "um aluno novo no alerta descreve a diferenca" do
    professor = Professor.create!(
      name: "Ana",
      email: "ana-aviso-novo-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    rule = professor.automation_rules.create!(kind: "monitoring", hour: 12, minute: 0, enabled: true, whatsapp: false)
    runner = Maestro::AutomationRunner.new(professor, now: Time.zone.parse("2026-12-06 12:30"))
    professor.automation_notices.create!(
      kind: "monitoring",
      title: "Monitoramento",
      body: "1 aluno está em alerta.",
      fingerprint: "monitoring:2026-12-05:9:2",
      payload: { "ids" => [ "9:2" ], "names" => { "9:2" => "Maria (2ª F)" } }
    )

    runner.send(
      :deliver_if_changed,
      rule: rule,
      snapshot: {
        "ids" => [ "9:2", "9:3" ],
        "names" => { "9:2" => "Maria (2ª F)", "9:3" => "Caio (2ª F)" }
      },
      title: "Monitoramento",
      url: "/monitoring"
    ) { |delta, previous|
      runner.send(:monitoring_change, 2, delta, previous)
    }

    aviso = professor.automation_notices.newest.first
    assert_equal 2, professor.automation_notices.where(kind: "monitoring").count
    assert_includes aviso.body, "+1 aluno entrou em alerta"
    assert_includes aviso.body, "Caio (2ª F)"
  end

  test "busca ativa so vence na segunda" do
    rule = AutomationRule.new(kind: "busca_ativa", enabled: true, hour: 7, minute: 0)

    assert rule.due?(Time.zone.parse("2026-11-30 08:00"))
    refute rule.due?(Time.zone.parse("2026-12-01 08:00"))
  end

  test "na segunda o aviso traz quem faltou dias letivos" do
    professor = Professor.create!(
      name: "Ana",
      email: "ana-busca-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = professor.grade_levels.create!(name: "3º ano")
    classroom = professor.classrooms.create!(name: "3ª N", school_year: 2026, grade_level: grade, active: true)
    student = professor.students.create!(name: "CAIO LIMA")
    enrollment = Enrollment.create!(
      professor: professor,
      student: student,
      classroom: classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
    [ 25, 26, 27 ].each do |day|
      AttendanceRecord.create!(
        professor: professor,
        enrollment: enrollment,
        attendance_date: Date.new(2026, 11, day),
        status: "absent"
      )
    end
    AutomationRule.ensure_defaults_for!(professor)
    professor.automation_rules.where.not(kind: "busca_ativa").update_all(enabled: false)

    Maestro::AutomationRunner.new(professor, now: Time.zone.parse("2026-11-30 08:00")).call

    aviso = professor.automation_notices.find_by!(kind: "busca_ativa")
    assert_includes aviso.body, "CAIO LIMA"
  end
end
