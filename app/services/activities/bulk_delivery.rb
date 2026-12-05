module Activities
  class BulkDelivery
    ACTIONS = %w[not_delivered waived extend].freeze

    def initialize(professor:, classroom:, activity_ids:, action:, due_on: nil)
      @professor = professor
      @classroom = classroom
      @activity_ids = Array(activity_ids).map(&:to_i).uniq
      @action = action.to_s
      @due_on = due_on
    end

    def call
      return Result.new(0, "Escolha ao menos uma atividade.") if activities.empty?
      return Result.new(0, "Escolha uma ação da limpeza.") unless ACTIONS.include?(@action)

      count = @action == "extend" ? extend! : decide!
      Result.new(count, message(count))
    end

    private

    Result = Data.define(:count, :message)

    def activities
      @activities ||= Activity
                      .joins(:lesson)
                      .where(lessons: { professor_id: @professor.id, classroom_id: @classroom.id }, id: @activity_ids)
                      .includes(:activity_submissions, :activity_recipients, adapted_versions: :activity_recipients)
                      .to_a
    end

    def students
      @students ||= Enrollment
                    .where(professor: @professor, classroom: @classroom, status: "active")
                    .includes(:student)
                    .map(&:student)
    end

    def extend!
      date = parse_date
      return 0 if date.blank? || date < Date.current

      activities.each { |activity| activity.update!(due_date: date) }
      activities.size
    end

    def decide!
      changed = 0
      activities.each do |activity|
        students.each do |student|
          next unless activity.required_delivery_for?(student)

          submission = activity.activity_submissions.find { |item| item.student_id == student.id }
          next if submission&.submitted_on.present?
          next if submission&.delivery_decision.present?

          record = submission || activity.activity_submissions.build(student: student, professor: @professor)
          record.delivery_decision = @action
          record.save!
          changed += 1
        end
      end
      changed
    end

    def parse_date
      Date.parse(@due_on.to_s)
    rescue Date::Error, ArgumentError, TypeError
      nil
    end

    def message(count)
      return "Nenhuma entrega em aberto foi alterada." if count.zero?

      case @action
      when "extend"
        "Estendi o prazo de #{count} #{count == 1 ? "atividade" : "atividades"}."
      when "waived"
        "Dispensei #{count} #{count == 1 ? "entrega" : "entregas"}."
      else
        "Marquei #{count} #{count == 1 ? "entrega" : "entregas"} como não entregue."
      end
    end
  end
end
