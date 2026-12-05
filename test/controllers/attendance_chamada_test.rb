require "test_helper"

class AttendanceChamadaTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "chamada-http-#{SecureRandom.hex(3)}@maestro.test",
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
    student = @professor.students.create!(name: "MARIA GABRIELA")
    @enrollment = Enrollment.create!(
      professor: @professor,
      student: student,
      classroom: @classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
  end

  test "a tela da chamada lista o aluno" do
    sign_in @professor
    get chamada_attendance_records_path(classroom_id: @classroom.id, attendance_date: "2026-12-04")
    assert_response :success
    assert_match "MARIA GABRIELA", response.body
    assert_match "Toque no nome", response.body
  end

  test "o sync repetido grava uma frequencia so" do
    sign_in @professor
    body = {
      classroom_id: @classroom.id,
      attendance_date: "2026-12-04",
      time_slot: "1º tempo",
      entries: [ { enrollment_id: @enrollment.id, status: "absent" } ]
    }
    2.times do
      post sync_attendance_records_path, params: body, as: :json
      assert_response :success
    end

    assert_equal 1, AttendanceRecord.where(enrollment: @enrollment).count
  end
end
