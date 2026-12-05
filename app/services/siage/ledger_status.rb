module Siage
  class LedgerStatus
    def initialize(professor)
      @professor = professor
    end

    def apply(lesson_ids:, status:, message: nil, failure_code: nil)
      return 0 unless SiageShipment::STATUSES.include?(status.to_s)

      lessons = @professor.lessons.where(id: Array(lesson_ids).map(&:to_i))
      updated = 0
      lessons.find_each do |lesson|
        upsert(lesson, status, message, failure_code)
        updated += 1
      end
      updated
    end

    def apply_lesson(lesson, status, message = nil, failure_code = nil)
      upsert(lesson, status, message, failure_code)
    end

    private

    def upsert(lesson, status, message, failure_code = nil)
      shipment = SiageShipment.where(professor: @professor, lesson: lesson).newest.first
      note = message.to_s.truncate(180).presence
      attrs = { status: status }
      attrs[:notes] = note if note
      attrs.merge!(failure_attrs(status, message, failure_code))

      if shipment
        shipment.update!(attrs)
        shipment
      else
        created = SiageShipment.record!(
          professor: @professor,
          classroom: lesson.classroom,
          lesson: lesson,
          kind: "lesson",
          status: status
        )
        created.update!(attrs.except(:status))
        created
      end
    end

    def failure_attrs(status, message, failure_code)
      if status.to_s == "failed"
        {
          failure_code: Siage::FailureCode.from(message, failure_code),
          failure_detail: message.to_s.truncate(180).presence
        }
      else
        { failure_code: nil, failure_detail: nil }
      end
    end
  end
end
