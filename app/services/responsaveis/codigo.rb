module Responsaveis
  module Codigo
    VALIDADE = 15.minutes
    ESPERA = 60.seconds
    TENTATIVAS = 8

    module_function

    def frase(tipo:)
      numero = format("%04d", SecureRandom.random_number(10_000))
      tipo == :senha ? "MAESTRO SENHA #{numero}" : "MAESTRO #{numero}"
    end

    def extrair(texto)
      limpo = texto.to_s.upcase.gsub(/\s+/, " ").strip
      if (achado = limpo.match(/\bMAESTRO SENHA (\d{4})\b/))
        [ :senha, "MAESTRO SENHA #{achado[1]}" ]
      elsif (achado = limpo.match(/\bMAESTRO (\d{4})\b/))
        [ :cadastro, "MAESTRO #{achado[1]}" ]
      end
    end
  end
end
