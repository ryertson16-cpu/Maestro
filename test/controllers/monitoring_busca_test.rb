require "test_helper"

class MonitoringBuscaTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "busca-http-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "3º ano")
    classroom = @professor.classrooms.create!(
      name: "3ª N",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @student = @professor.students.create!(name: "MARIA GABRIELA")
    enrollment = Enrollment.create!(
      professor: @professor,
      student: @student,
      classroom: classroom,
      enrolled_on: Date.new(2026, 10, 6),
      status: "active"
    )
    [ Date.new(2026, 12, 1), Date.new(2026, 12, 2), Date.new(2026, 12, 4) ].each do |date|
      AttendanceRecord.create!(
        professor: @professor,
        enrollment: enrollment,
        attendance_date: date,
        status: "absent"
      )
    end
  end

  test "a lista aparece e um clique registra o contato" do
    travel_to Time.zone.local(2026, 12, 5, 10, 0, 0) do
      sign_in @professor
      get monitoring_busca_ativa_path
      assert_response :success
      assert_match "MARIA GABRIELA", response.body

      post monitoring_busca_contato_path, params: { student_id: @student.id }
      assert_redirected_to monitoring_busca_ativa_path
      follow_redirect!
      assert_match "Contato feito", response.body
      assert OutreachContact.exists?(student: @student, channel: "registro")
    end
  end
end
