module Responsaveis
  module Email
    FORMATO = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

    module_function

    def valido?(valor)
      valor.to_s.match?(FORMATO)
    end

    def mascarar(valor)
      local, dominio = valor.to_s.split("@", 2)
      return if local.blank? || dominio.blank?

      "#{local[0]}***@#{dominio}"
    end
  end
end