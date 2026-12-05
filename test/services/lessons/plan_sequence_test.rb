require "test_helper"

class Lessons::PlanSequenceTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  setup do
    @professor = Professor.create!(
      name: "Ana",
      email: "plano-#{SecureRandom.hex(3)}@maestro.test",
      password: "password123",
      password_confirmation: "password123"
    )
    @course = @professor.courses.create!(
      name: "Química",
      knowledge_area: "ciencias_da_natureza",
      active: true
    )
    grade = @professor.grade_levels.create!(name: "2º ano")
    @classroom = @professor.classrooms.create!(
      name: "2ª H",
      school_year: 2026,
      grade_level: grade,
      active: true
    )
    @skill = BnccSkill.create!(
      code: "EM13CNT104-#{SecureRandom.hex(2)}",
      component: "Ciências da Natureza",
      stage: "Ensino médio",
      description: "Avaliar benefícios e riscos de materiais a partir da toxicidade."
    )
  end

  test "sem chave do assistente o rascunho sai da habilidade" do
    template = @professor.lesson_plan_templates.new(skill_codes: @skill.code, course: @course)
    Lessons::PlanDraft.fill!(template)

    assert_includes template.objective, "toxicidade"
    assert_equal @skill.code, template.skills
    assert template.evaluation.present?
    assert_not template.persisted?
  end

  test "criar o horario da semana usa temas diferentes na ordem do plano" do
    primeiro = @professor.lesson_plan_templates.create!(
      title: "Toxicidade",
      theme: "Toxicidade dos materiais",
      course: @course,
      sequence_position: 1,
      objective: "Avaliar riscos.",
      skill_codes: @skill.code
    )
    segundo = @professor.lesson_plan_templates.create!(
      title: "Reatividade",
      theme: "Reatividade dos materiais",
      course: @course,
      sequence_position: 2
    )
    day = Date.new(2026, 10, 22)
    [1, 2].each do |period|
      @professor.timetable_entries.create!(
        classroom: @classroom,
        course: @course,
        weekday: day.cwday,
        period: period,
        time_slot: "#{period}º tempo"
      )
    end

    result = SchoolCalendar::LessonFactory.new(
      professor: @professor,
      classroom: @classroom,
      starts_on: day,
      ends_on: day
    ).call

    themes = @professor.lessons.where(classroom: @classroom, lesson_date: day).order(:siage_time_slot).map(&:theme)
    assert_equal 2, result[:created]
    assert_equal ["Toxicidade dos materiais", "Reatividade dos materiais"], themes
    assert_equal [primeiro.id, segundo.id], @professor.lessons.where(lesson_date: day).order(:siage_time_slot).map(&:lesson_plan_template_id)
  end
end
