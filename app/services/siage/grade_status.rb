module Siage
  class GradeStatus
    def initialize(professor)
      @professor = professor
    end

    def apply(classroom:, bimester:, status:, message: nil, failure_code: nil)
      return unless SiageShipment::STATUSES.include?(status.to_s)
      return unless classroom && (1..4).cover?(bimester.to_i)
      return unless classroom.professor_id == @professor.id

      note = message.to_s.truncate(180).presence
      shipment = SiageShipment.existing_for(
        professor: @professor,
        classroom: classroom,
        lesson: nil,
        kind: "grades",
        bimester: bimester
      )
      attrs = { status: status }
      attrs[:notes] = note if note
      attrs.merge!(failure_attrs(status, message, failure_code))

      if shipment
        shipment.update!(attrs)
        shipment
      else
        created = SiageShipment.record!(
          professor: @professor,
          classroom: classroom,
          kind: "grades",
          bimester: bimester,
          status: status
        )
        created.update!(attrs.except(:status))
        created
      end
    end

    private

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
