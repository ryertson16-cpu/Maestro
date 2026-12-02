module Maestro
  class PortalConfig
    def self.forcar_troca_senha
      valor = ENV.fetch("PORTAL_FORCAR_TROCA_SENHA", "true")
      ActiveModel::Type::Boolean.new.cast(valor)
    end

    def self.responsaveis_ativos?
      ActiveModel::Type::Boolean.new.cast(ENV.fetch("PORTAL_RESPONSAVEIS_ATIVO", "false"))
    end
  end
end
