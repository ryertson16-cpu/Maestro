require "test_helper"

class StudentsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "students-#{SecureRandom.hex(4)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    sign_in @professor

    grade = @professor.grade_levels.create!(name: "3º ano")
    @classroom = @professor.classrooms.create!(
      name: "3ª M",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @student = @professor.students.create!(name: "ANDRIELE YASMIN MONTEIRO DE SOUZA")
    Enrollment.create!(
      professor: @professor,
      student: @student,
      classroom: @classroom,
      enrolled_on: Date.current,
      status: "active"
    )
  end

  test "student profile shows the bimester strip and keeps account actions on edit" do
    get student_path(@student)

    assert_response :success
    assert_includes response.body, "Frequência do"
    assert_includes response.body, "Média do período"
    assert_includes response.body, "data-indicator-key=\"ano\""
    assert_includes response.body, "Entra no portal com"
    assert_includes response.body, "andriele yasmin monteiro de souza"
    assert_not_includes response.body, "Excluir aluno"

    get edit_student_path(@student)

    assert_response :success
    assert_includes response.body, "Excluir aluno"
    assert_includes response.body, "Resetar senha do portal"
  end

  test "edit hides delete when the student already has attendance" do
    enrollment = @student.enrollments.first
    AttendanceRecord.create!(
      professor: @professor,
      enrollment: enrollment,
      attendance_date: Date.new(2026, 12, 4),
      status: "present"
    )

    get edit_student_path(@student)

    assert_response :success
    assert_not_includes response.body, "Excluir aluno"
    assert_includes response.body, "já tem nota ou chamada"
  end

  test "destroy removes the student even with enrollment history" do
    delete student_path(@student)

    assert_redirected_to classroom_path(@classroom)
    follow_redirect!
    assert_includes response.body, "foi excluído do cadastro"
    assert_nil Student.find_by(id: @student.id)
    assert_equal 0, Enrollment.where(student_id: @student.id).count
  end

  test "student profile and pdf include the final exam and the situation after it" do
    (1..4).each do |bimestre|
      OfficialGrade.create!(
        student: @student,
        classroom: @classroom,
        disciplina: "Química",
        disciplina_key: OfficialGrade.chave("Química"),
        bimester: bimestre,
        period_average: 5,
        source: "siage",
        imported_at: Time.current,
        imported_by_professor: @professor
      )
    end
    FinalExamScore.create!(
      student: @student,
      classroom: @classroom,
      professor: @professor,
      score: 5
    )

    get student_path(@student)

    assert_response :success
    assert_includes response.body, "Prova final"
    assert_includes response.body, "5,0"
    assert_includes response.body, "Aprovado"

    get report_student_path(@student, format: :pdf)

    assert_equal "application/pdf", response.media_type
    texto = PDF::Reader.new(StringIO.new(response.body)).pages.map(&:text).join("\n")
    assert_includes texto, "Prova final"
    assert_includes texto, "3ª M"
    assert_includes texto, "5,0"
    assert_includes texto, "Aprovado"
  end

  test "student profile accepts a pedagogical occurrence" do
    get student_path(@student)
    assert_response :success
    assert_includes response.body, "Ocorrências pedagógicas"

    assert_difference -> { @student.student_occurrences.count }, 1 do
      post student_occurrences_path(@student), params: {
        student_occurrence: {
          occurred_on: Date.current,
          kind: "exit",
          body: "Saiu com a responsável.",
          classroom_id: @classroom.id
        }
      }
    end

    assert_redirected_to student_path(@student)
    occurrence = @student.student_occurrences.last
    assert_equal "exit", occurrence.kind
    assert_includes occurrence.whatsapp_url, "wa.me"
  end
end
