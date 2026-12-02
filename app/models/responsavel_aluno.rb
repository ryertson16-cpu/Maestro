class ResponsavelAluno < ApplicationRecord
  PARENTESCOS = [ "mãe", "pai", "avó", "outro" ].freeze

  belongs_to :responsavel
  belongs_to :portal_account

  validates :parentesco, inclusion: { in: PARENTESCOS }
  validates :portal_account_id, uniqueness: { scope: :responsavel_id }
end
