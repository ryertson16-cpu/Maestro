module Grades
  class ResultadoAnual
    MEDIA_APROVACAO = BigDecimal("6")
    NOTA_MAXIMA = BigDecimal("10")

    def self.call(notas)
      lista = Array(notas)
      registradas = lista.select { |nota| NumericScore.recorded?(nota) }
      media = registradas.empty? ? nil : (registradas.sum(&:to_d) / registradas.size).round(2)
      completa = lista.size == 4 && registradas.size == 4

      unless completa
        return { media: media, resultado: :em_andamento, nota_recuperacao: nil }
      end

      if media >= MEDIA_APROVACAO
        return { media: media, resultado: :aprovado, nota_recuperacao: nil }
      end

      necessaria = nota_necessaria(media)
      if necessaria > NOTA_MAXIMA
        { media: media, resultado: :reprovado, nota_recuperacao: nil }
      else
        { media: media, resultado: :recuperacao, nota_recuperacao: necessaria }
      end
    end

    # Tabela de pontos da prova final da Paraíba.
    # 100 pontos (média 2,5) pedem 8,8; 200 pedem 5,0; 239 pedem 3,5.
    # A conta é (média × 6 + prova × 4) / 10 = 5.
    def self.nota_necessaria(media)
      ((BigDecimal("50") - BigDecimal("6") * media.to_d) / 4).round(1, half: :up)
    end
  end
end
