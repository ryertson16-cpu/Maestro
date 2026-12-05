module Portal
  class Avisos
    Item = Data.define(:student_name, :title, :due_on, :classroom_name)

    def self.prazos(portal_account, on: Date.current)
      return [] if portal_account.blank?

      students = portal_account.students.to_a
      return [] if students.empty?

      classroom_ids = Enrollment.where(student_id: students.map(&:id), status: "active").distinct.pluck(:classroom_id)
      activities = Activity
                   .joins(:lesson)
                   .where(lessons: { classroom_id: classroom_ids }, due_date: on + 1.day)
                   .includes(lesson: :classroom)

      activities.flat_map do |activity|
        students.filter_map do |student|
          next unless activity.required_delivery_for?(student)

          Item.new(
            student_name: student.name,
            title: activity.title,
            due_on: activity.due_date,
            classroom_name: activity.lesson.classroom.name
          )
        end
      end
    end
  end
end
