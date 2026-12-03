module Siage
  module OfficialGradesHelper
    def resumo_notas_oficiais(valores)
      valores = valores.to_h
      partes = (1..3).map do |numero|
        texto = "#{numero}ª un.: #{formatar_nota_oficial(valores["unit#{numero}_score"])}"
        recuperacao = valores["unit#{numero}_recovery"]
        texto = "#{texto} (rec. #{formatar_nota_oficial(recuperacao)})" if recuperacao.present?
        texto
      end
      if valores["global_recovery"].present?
        partes << "REC global: #{formatar_nota_oficial(valores["global_recovery"])}"
      end
      partes << "Média: #{formatar_nota_oficial(valores["period_average"])}"
      partes.join(" · ")
    end

    def formatar_nota_oficial(valor)
      return "—" if valor.nil? || valor == ""

      number_with_precision(valor, precision: 1, separator: ",")
    end
  end
end