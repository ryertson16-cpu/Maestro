module GradesHelper
  def nota_da_tela(valor)
    return "—" unless NumericScore.recorded?(valor)

    number_with_precision(valor, precision: 1, separator: ",")
  end
end
