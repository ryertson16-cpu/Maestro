module Lessons
  class NextPlan
    def self.for(professor:, classroom:, course:)
      used = professor.lessons
                      .where(classroom: classroom)
                      .where.not(lesson_plan_template_id: nil)
                      .select(:lesson_plan_template_id)
      scope = professor.lesson_plan_templates.where.not(id: used)
      if course
        match = scope.where(course_id: course.id).order(:sequence_position, :id).first
        return match if match
      end

      scope.where(course_id: nil).order(:sequence_position, :id).first
    end
  end
end
