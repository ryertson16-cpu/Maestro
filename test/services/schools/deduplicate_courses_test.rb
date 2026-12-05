require "test_helper"

class Schools::DeduplicateCoursesTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana Souza",
      email: "curso-dup-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    serie = @professor.grade_levels.create!(name: "2º ano", active: true)
    @manual = @professor.school_courses.create!(name: "Informática", active: true)
    @siage = @professor.school_courses.create!(name: "INFORMÁTICA", active: true)
    @sala = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: serie,
      school_course: @siage,
      active: true
    )
    disciplina = @professor.courses.create!(name: "Programação", knowledge_area: "base_tecnica", active: true)
    CourseDiscipline.create!(school_course: @manual, course: disciplina, position: 0)
  end

  test "junta o curso digitado com o importado do siage" do
    assert_equal 1, Schools::DeduplicateCourses.call(@professor)

    assert_equal 1, @professor.school_courses.count
    assert_equal @siage.id, @sala.reload.school_course_id
    assert @siage.courses.exists?(name: "Programação")
    assert_not SchoolCourse.exists?(@manual.id)
  end
end
