module Activities
  class Reteach
    def self.needed?(correct:, wrong:)
      total = correct.to_i + wrong.to_i
      return false if total.zero?

      (wrong.to_f / total) > 0.6
    end

    def self.lesson!(professor, source, item)
      classroom = source.lesson.classroom
      theme = "Reensino: #{item.prompt.to_s.squish.truncate(80)}"
      lesson = professor.lessons.find_or_initialize_by(
        classroom: classroom,
        lesson_date: Date.current,
        theme: theme
      )
      lesson.course = source.lesson.course if lesson.course_id.blank?
      lesson.skills = skill_of(item) if lesson.skills.blank?
      lesson.siage_time_slot = lesson.siage_time_slot.presence || "1º tempo"
      lesson.save!
      lesson
    end

    def self.recovery!(professor, source, item)
      skill = skill_of(item)
      return if skill.blank?

      questions = professor.questions.where(bncc_skill: skill).order(:id).limit(8).to_a
      return if questions.empty?

      classroom = source.lesson.classroom
      theme = "Recuperação: #{item.prompt.to_s.squish.truncate(80)}"
      lesson = professor.lessons.find_or_initialize_by(
        classroom: classroom,
        lesson_date: Date.current,
        theme: theme
      )
      lesson.course = source.lesson.course if lesson.course_id.blank?
      lesson.skills = skill
      lesson.siage_time_slot = lesson.siage_time_slot.presence || "1º tempo"
      lesson.has_activity = true
      lesson.save!

      activity = lesson.activity || lesson.create_activity!(
        title: theme,
        activity_type: "Lista de exercícios",
        due_date: Date.current + 7.days,
        bimester: source.bimester,
        weight: 1,
        maximum_score: 10
      )
      existing = activity.activity_questions.map(&:question_id)
      questions.each_with_index do |question, index|
        next if existing.include?(question.id)

        activity.activity_questions << ActivityQuestion.snapshot_from(question, position: index + 1)
      end
      activity
    end

    def self.skill_of(item)
      item.bncc_skill.presence || item.question&.bncc_skill
    end
  end
end
