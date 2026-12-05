class PendingAction < ApplicationRecord
  TOOLS = %w[criar_aulas marcar_falta reenviar_falhas lancar_entrega].freeze
  STATUSES = %w[pending confirmed cancelled].freeze

  belongs_to :professor

  validates :tool, inclusion: { in: TOOLS }
  validates :status, inclusion: { in: STATUSES }
  validates :summary, presence: true

  def pending?
    status == "pending"
  end
end
