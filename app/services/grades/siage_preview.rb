module Grades
  class SiagePreview
    Result = Data.define(:value, :official, :differs, :late_counts, :rule_label)

    def self.call(student:, classroom:, bimester:)
      new(student:, classroom:, bimester:).call
    end

    def initialize(student:, classroom:, bimester:)
      @student = student
      @classroom = classroom
      @bimester = bimester.to_i
    end

    def call
      policy = GradingPolicy.for(@classroom.course)
      oficial = official_grade
      value = average_for(oficial, policy)
      official_value = oficial&.period_average
      differs = value.present? &&
                NumericScore.recorded?(official_value) &&
                value.to_d.round(1) != official_value.to_d.round(1)

      Result.new(
        value: value,
        official: official_value,
        differs: differs,
        late_counts: policy.late_counts,
        rule_label: policy.rule_label
      )
    end

    private

    def official_grade
      notas = OfficialGrade.where(student: @student, classroom: @classroom, bimester: @bimester).to_a
      Grades::MediaBimestral.escolher(notas, @classroom)
    end

    def average_for(oficial, policy)
      return if oficial.blank?

      pairs = (1..3).filter_map do |unit|
        value = unit_value(oficial, unit, policy)
        next if value.nil?

        [ value, policy.weight_for(unit) ]
      end
      return if pairs.empty?

      weight = pairs.sum { |_value, item| item }
      return if weight.zero?

      (pairs.sum { |value, item| value * item } / weight).round(1)
    end

    def unit_value(oficial, unit, policy)
      score = recorded(oficial.public_send("unit#{unit}_score"))
      recovery = recorded(oficial.public_send("unit#{unit}_recovery"))
      return if score.nil? && recovery.nil?
      return score if recovery.nil?
      return recovery if score.nil?

      if policy.rec_rule == "media"
        ((score + recovery) / 2).round(2)
      else
        [ score, recovery ].max
      end
    end

    def recorded(value)
      return unless NumericScore.recorded?(value)

      value.to_d
    end
  end
end
