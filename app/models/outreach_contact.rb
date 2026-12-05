class OutreachContact < ApplicationRecord
  CHANNELS = %w[registro email].freeze

  belongs_to :professor
  belongs_to :student

  validates :channel, inclusion: { in: CHANNELS }
  validates :contacted_at, presence: true
end
