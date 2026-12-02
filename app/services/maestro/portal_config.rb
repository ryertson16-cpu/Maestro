module Maestro
  class PortalConfig
    def self.forcar_troca_senha
      valor = ENV.fetch("PORTAL_FORCAR_TROCA_SENHA", "true")
      ActiveModel::Type::Boolean.new.cast(valor)
    end
  end
end
