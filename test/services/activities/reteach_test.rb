require "test_helper"

class Activities::ReteachTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "reensino-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @lesson = @professor.lessons.create!(
      classroom: @classroom,
      lesson_date: Date.new(2026, 12, 2),
      theme: "Superfície de contato"
    )
    @activity = @lesson.activities.create!(
      title: "Prova",
      activity_type: "Prova",
      due_date: Date.new(2026, 12, 2),
      bimester: 4,
      weight: 1,
      maximum_score: 10
    )
    @question = @professor.questions.create!(
      prompt: "O que é superfície de contato?",
      kind: "discursive",
      points: 2,
      bncc_skill: "EF06CI05"
    )
    @outra = @professor.questions.create!(
      prompt: "Dê um exemplo de superfície de contato.",
      kind: "discursive",
      points: 2,
      bncc_skill: "EF06CI05"
    )
    @item = @activity.activity_questions.create!(
      question: @question,
      position: 1,
      prompt: @question.prompt,
      kind: "discursive",
      points: 2,
      bncc_skill: "EF06CI05"
    )
  end

  test "mais de 60 por cento de erro pede reensino" do
    assert Activities::Reteach.needed?(correct: 1, wrong: 4)
    refute Activities::Reteach.needed?(correct: 3, wrong: 1)
  end

  test "planejar reensino cria a aula e montar recuperacao traz a mesma habilidade" do
    aula = Activities::Reteach.lesson!(@professor, @activity, @item)
    recuperacao = Activities::Reteach.recovery!(@professor, @activity, @item)

    assert_includes aula.theme, "Reensino"
    assert_includes aula.theme, "superfície de contato"
    assert_equal "EF06CI05", recuperacao.activity_questions.first.bncc_skill
    assert_equal 2, recuperacao.activity_questions.count
    assert_equal @classroom, recuperacao.lesson.classroom
  end
end
