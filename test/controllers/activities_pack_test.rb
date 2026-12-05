require "test_helper"

class ActivitiesPackTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "act-ctrl-#{SecureRandom.hex(4)}@maestro.test",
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
    lesson = @professor.lessons.create!(
      classroom: @classroom,
      lesson_date: Date.new(2026, 10, 12),
      theme: "Célula",
      has_activity: true
    )
    @activity = lesson.create_activity!(
      title: "Lista",
      activity_type: "Lista de exercícios",
      due_date: Date.new(2026, 10, 14),
      bimester: 1,
      weight: 1,
      maximum_score: 10
    )
    sign_in @professor
  end

  test "activities page shows copy pack button and receive form" do
    get grade_levels_path(classroom_id: @classroom.id, activity_id: @activity.id)

    assert_response :success
    assert_select "h2", text: "Receber atividades de outro caderno"
    assert_select "form[action=?]", import_activities_path
    assert_select "button", text: "Copiar pacote"
    assert_select "form.activity-classification-form a", count: 0
    assert_select ".activity-card-actions a", text: "Prova"
    assert_select "h3", text: "Configuração"
    assert_select "h3", text: "Impressão"
    assert_select "h3", text: "Compartilhar"
    assert_select "details.lesson-pack-receiver"
    assert_select ".activity-tracking-section .lesson-actions", count: 0
    assert_match(/Peso 1,0/, response.body)
  end

  test "warns when the selected classroom has inactive students" do
    student = @professor.students.create!(name: "Carlos Inativo")
    Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "finished"
    )

    get grade_levels_path(classroom_id: @classroom.id)

    assert_response :success
    assert_match(/1\s+aluno inativo\s+nesta turma/, response.body)
    assert_match(/Carlos Inativo/, response.body)
    assert_match(/Averigue se a matrícula ainda deve continuar aqui/, response.body)
    assert_match(/está inativo nesta turma e não está ativo em outra/, response.body)
    assert_select "button", text: "Excluir desta lista"

    here = student.enrollments.find_by!(classroom: @classroom)
    patch dismiss_from_activities_enrollment_path(here)

    assert_redirected_to grade_levels_path(classroom_id: @classroom.id)
    assert_nil Enrollment.find_by(id: here.id)
    assert_nil Student.find_by(id: student.id)
    follow_redirect!
    assert_match(/foi excluído do Maestro/, response.body)
    assert_no_match(/Excluir desta lista/, response.body)
    assert_no_match(/não está ativo em outra/, response.body)
  end

  test "offers to move an inactive student who is active in another classroom" do
    student = @professor.students.create!(name: "Carlos Inativo")
    Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "finished"
    )
    other = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: @classroom.grade_level,
      active: true
    )
    Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: other,
      enrolled_on: Date.current,
      status: "active"
    )

    get grade_levels_path(classroom_id: @classroom.id, activity_id: @activity.id)

    assert_response :success
    assert_match(/está inativo nesta turma e ativo em/, response.body)
    assert_select "a[href=?]", grade_levels_path(classroom_id: other.id), text: "Levar para 2ª H"
    assert_select "button", text: "Trazer para esta turma"
    assert_select "button", text: "Excluir desta lista"
    assert_select "button", text: "Excluir de todas as listas"
    assert_match(/Ativo em 2ª H/, response.body)

    here = student.enrollments.find_by!(classroom: @classroom)
    there = student.enrollments.find_by!(classroom: other)
    patch reclaim_enrollment_path(here)

    assert_redirected_to grade_levels_path(classroom_id: @classroom.id)
    assert_equal "active", here.reload.status
    assert_equal "finished", there.reload.status
    follow_redirect!
    assert_match(/voltou para 2ª F/, response.body)
    assert_no_match(/Carlos Inativo está inativo nesta turma e ativo em/, response.body)
  end

  test "drops an inactive student from this activity list while they stay active elsewhere" do
    student = @professor.students.create!(name: "Carlos Inativo")
    here = Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "finished"
    )
    other = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: @classroom.grade_level,
      active: true
    )
    there = Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: other,
      enrolled_on: Date.current,
      status: "active"
    )

    AttendanceRecord.create!(
      professor: @professor,
      enrollment: here,
      attendance_date: Date.current,
      status: "absent"
    )

    patch dismiss_from_activities_enrollment_path(here)

    assert_redirected_to grade_levels_path(classroom_id: @classroom.id)
    assert_nil Enrollment.find_by(id: here.id)
    assert_equal 0, AttendanceRecord.where(enrollment_id: here.id).count
    assert Student.exists?(student.id)
    assert_equal "active", there.reload.status
    follow_redirect!
    assert_match(/registros desta turma foram excluídos/, response.body)
    assert_no_match(/ativo em 2ª H/, response.body)

    get grade_levels_path(classroom_id: other.id)
    assert_match(/Carlos Inativo/, response.body)
    assert_select "button", text: "Excluir desta lista"
    assert_select "button", text: "Excluir de todas as listas"
  end

  test "drops an inactive student from every classroom and deletes the records" do
    student = @professor.students.create!(name: "Carlos Inativo")
    here = Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "finished"
    )
    other = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: @classroom.grade_level,
      active: true
    )
    there = Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: other,
      enrolled_on: Date.current,
      status: "active"
    )

    AttendanceRecord.create!(
      professor: @professor,
      enrollment: there,
      attendance_date: Date.current,
      status: "present"
    )
    OfficialGrade.create!(
      student: student,
      classroom: other,
      imported_by_professor: @professor,
      disciplina: "Química",
      disciplina_key: "quimica",
      source: "siage",
      imported_at: Time.current,
      bimester: 4
    )

    patch dismiss_from_all_activities_enrollment_path(here)

    assert_redirected_to grade_levels_path(classroom_id: @classroom.id)
    assert_nil Student.find_by(id: student.id)
    assert_equal 0, Enrollment.where(id: [ here.id, there.id ]).count
    assert_equal 0, AttendanceRecord.where(enrollment_id: there.id).count
    assert_equal 0, OfficialGrade.where(student_id: student.id).count
    follow_redirect!
    assert_match(/excluído do Maestro, com todos os registros/, response.body)

    get grade_levels_path(classroom_id: other.id)
    assert_response :success
    assert_no_match(/Carlos Inativo/, response.body)
  end

  test "offers the same actions for an active student" do
    student = @professor.students.create!(name: "Ana Ativa")
    Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "active"
    )

    get grade_levels_path(classroom_id: @classroom.id)

    assert_response :success
    assert_match(/Alunos desta turma/, response.body)
    assert_match(/Ana Ativa/, response.body)
    assert_match(/está ativo nesta turma\./, response.body)
    assert_select "button", text: "Excluir desta lista"
    assert_select "button", text: "Excluir de todas as listas"
    assert_select "button", text: "Trazer para esta turma", count: 0
  end

  test "exports an activity pack as json" do
    get export_activity_path(@activity, format: :json)

    assert_response :success
    payload = JSON.parse(response.body)
    assert_equal "maestro.activity.pack", payload["format"]
    assert_equal "Lista", payload["activities"].first["activity"]["title"]
  end

  test "imports a pasted activity pack" do
    other = Professor.create!(
      name: "Outro",
      email: "act-other-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    pack = Activities::Packager.new(activities: [ @activity ]).to_pretty_json
    sign_in other

    assert_difference -> { Activity.joins(:lesson).where(lessons: { professor_id: other.id }).count }, 1 do
      post import_activities_path, params: { pack: pack }
    end

    assert_redirected_to grade_levels_path
    follow_redirect!
    assert_match(/atividade\(s\) recebida/, response.body)
  end
end
