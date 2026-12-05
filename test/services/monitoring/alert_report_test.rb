require "test_helper"

class Monitoring::AlertReportTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "alerta-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    curso = @professor.courses.create!(name: "Química", knowledge_area: "matematica", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª H",
      school_year: Date.current.year,
      grade_level: serie,
      course: curso,
      active: true
    )
    @alunos = 2.times.map do |index|
      aluno = @professor.students.create!(name: "Aluno #{index}")
      Enrollment.create!(
        professor: @professor,
        student: aluno,
        classroom: @sala,
        enrolled_on: Date.current,
        status: "active"
      )
      aluno
    end
  end

  test "prova sem nota vira uma pendencia do professor e nao alerta a turma" do
    aula = @professor.lessons.create!(
      classroom: @sala,
      course: @sala.course,
      lesson_date: Date.current - 2,
      theme: "Base"
    )
    Activity.create!(
      lesson: aula,
      title: "Prova da Base",
      activity_type: "Prova",
      due_date: Date.current - 1,
      bimester: 1,
      weight: 1,
      visible_to_students: true
    )

    report = Monitoring::AlertReport.new(professor: @professor, classroom: @sala)

    assert_equal 0, report.total_alert_count
    assert_equal [ "Prova da Base" ], report.teacher_pendings.map { |item| item[:activity].title }
    assert report.student_rows.none?(&:alerted?)
  end

  test "aluno sem nota numa prova ja lancada continua em alerta" do
    aula = @professor.lessons.create!(
      classroom: @sala,
      course: @sala.course,
      lesson_date: Date.current - 2,
      theme: "Base"
    )
    atividade = Activity.create!(
      lesson: aula,
      title: "Prova da Base",
      activity_type: "Prova",
      due_date: Date.current - 1,
      bimester: 1,
      weight: 1,
      visible_to_students: true
    )
    ActivitySubmission.create!(
      activity: atividade,
      student: @alunos.first,
      professor: @professor,
      score: 8
    )

    report = Monitoring::AlertReport.new(professor: @professor, classroom: @sala)

    assert_empty report.teacher_pendings
    assert_equal 1, report.total_alert_count
    assert_equal @alunos.second.name, report.visible_rows.first.student.name
  end
end
