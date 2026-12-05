module Siage
  class RetryFailed
    def initialize(professor)
      @professor = professor
    end

    def call(classroom_id: nil, failure_code: nil)
      classroom = classroom_for(classroom_id)
      return 0 if classroom_id.present? && classroom.nil?

      code = failure_code.presence
      count = 0
      each_failed(classroom) do |shipment|
        next if code && shipment.failure_code != code

        shipment.update!(status: "pending", failure_code: nil, failure_detail: nil)
        count += 1
      end
      count
    end

    private

    def classroom_for(classroom_id)
      return if classroom_id.blank?

      @professor.classrooms.find_by(id: classroom_id)
    end

    def each_failed(classroom)
      Siage::Ledger.new(professor: @professor, classroom: classroom).rows.each do |row|
        yield row.shipment if row.status == "failed" && row.shipment
      end
      Siage::GradeLedger.new(professor: @professor, classroom: classroom).rows.each do |row|
        yield row.shipment if row.status == "failed" && row.shipment
      end
    end
  end
end
