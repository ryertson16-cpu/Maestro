class CouncilNote < ApplicationRecord
  TRENDS = Council::Trend::LABELS.keys.freeze

  belongs_to :professor
  belongs_to :classroom
  belongs_to :student

  validates :bimester, presence: true, inclusion: { in: 1..4 }
  validates :body, presence: true
  validates :trend, inclusion: { in: TRENDS }, allow_nil: true
  validates :student_id, uniqueness: { scope: %i[classroom_id bimester] }

  def trend_label
    return unless has_attribute?(:trend)

    Council::Trend::LABELS[trend]
  end
end
