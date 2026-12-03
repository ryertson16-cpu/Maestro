class AuditEvent < ApplicationRecord
  belongs_to :professor, optional: true

  validates :action, presence: true
end