class OfficialGradeImport < ApplicationRecord
  STATUSES = %w[pending_review applied cancelled empty failed].freeze

  belongs_to :professor

  validates :status, inclusion: { in: STATUSES }

  scope :newest, -> { order(created_at: :desc) }

  def pending_review?
    status == "pending_review"
  end
end