module Schools
  class DeduplicateCourses
    def self.call(professor)
      new(professor).call
    end

    def initialize(professor)
      @professor = professor
    end

    def call
      merged = 0
      groups = @professor.school_courses.includes(:course_disciplines).group_by do |course|
        Lessons::NameMatcher.normalize(course.name)
      end

      groups.each_value do |courses|
        next if courses.size < 2

        keeper = courses.max_by { |course| rank(course) }
        (courses - [ keeper ]).each do |duplicate|
          fold!(duplicate, keeper)
          merged += 1
        end
      end

      merged
    end

    private

    def rank(course)
      [
        Classroom.where(school_course_id: course.id).count,
        course.course_disciplines.size,
        -course.id
      ]
    end

    def fold!(duplicate, keeper)
      Classroom.where(school_course_id: duplicate.id).update_all(school_course_id: keeper.id)
      duplicate.course_disciplines.each do |link|
        next if keeper.course_disciplines.exists?(course_id: link.course_id)

        link.update!(school_course: keeper)
      end
      duplicate.reload.destroy!
    end
  end
end
