class PortalAcesso < ApplicationRecord
  self.table_name = "portal_acessos"

  belongs_to :acessavel, polymorphic: true
end
