require "test_helper"

class Grades::SiagePreviewTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "previa-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    @course = @professor.courses.create!(name: "Química", knowledge_area: "ciencias_da_natureza")
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª F",
      school_year: 2026,
      grade_level: grade,
      course: @course,
      active: true
    )
    @student = @professor.students.create!(name: "MARIA GABRIELA")
  end

  test "a previa com pesos iguais coincide com a media oficial" do
    criar_nota(period_average: 7, unit1_score: 8, unit2_score: 4, unit2_recovery: 7, unit3_score: 6)

    previa = @student.siage_preview(1, classroom: @classroom)

    assert_equal 7, previa.value.to_f
    refute previa.differs
  end

  test "fazer media marca a diferenca quando a oficial usou a substituicao" do
    criar_nota(period_average: 7, unit1_score: 8, unit2_score: 4, unit2_recovery: 7, unit3_score: 6)
    policy = GradingPolicy.for(@course)
    policy.update!(rec_rule: "media", weights: { "1" => 1, "2" => 1, "3" => 1 })

    previa = @student.siage_preview(1, classroom: @classroom)

    assert_equal 6.5, previa.value.to_f
    assert previa.differs
  end

  private

  def criar_nota(**valores)
    OfficialGrade.create!(
      {
        student: @student,
        classroom: @classroom,
        course: @course,
        disciplina: "Química",
        disciplina_key: OfficialGrade.chave("Química"),
        bimester: 1,
        source: "siage",
        imported_at: Time.current,
        imported_by_professor: @professor
      }.merge(valores)
    )
  end
end
