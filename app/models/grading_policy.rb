class GradingPolicy < ApplicationRecord
  RULES = {
    "substitui" => "Substitui a menor",
    "media" => "Faz média"
  }.freeze

  belongs_to :course

  validates :rec_rule, inclusion: { in: RULES.keys }
  validates :course_id, uniqueness: true

  def self.for(course)
    return fallback if course.blank?

    find_or_initialize_by(course: course) do |policy|
      policy.weights = fallback_weights
      policy.rec_rule = "substitui"
      policy.late_counts = false
    end
  end

  def self.fallback
    new(weights: fallback_weights, rec_rule: "substitui", late_counts: false)
  end

  def self.fallback_weights
    { "1" => 1, "2" => 1, "3" => 1 }
  end

  def weight_for(unit)
    value = weights.to_h[unit.to_s].to_d
    value.positive? ? value : 1.to_d
  end

  def rule_label
    RULES.fetch(rec_rule, rec_rule)
  end
end
