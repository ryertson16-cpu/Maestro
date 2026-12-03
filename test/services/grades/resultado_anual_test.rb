require "test_helper"

class Grades::ResultadoAnualTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "a tabela da prova final pede a nota da recuperacao" do
    tabela = {
      100 => "8.8",
      101 => "8.7",
      112 => "8.3",
      147 => "7.0",
      173 => "6.0",
      174 => "6.0",
      175 => "5.9",
      200 => "5.0",
      239 => "3.5"
    }

    tabela.each do |pontos, nota|
      media = BigDecimal(pontos) / 40
      assert_equal BigDecimal(nota), Grades::ResultadoAnual.nota_necessaria(media), "pontos #{pontos}"
    end
  end

  test "media anual de 6 ou mais aprova e abaixo disso vai para recuperacao" do
    aprovado = Grades::ResultadoAnual.call([ 6, 6, 6, 6 ])
    assert_equal :aprovado, aprovado[:resultado]
    assert_nil aprovado[:nota_recuperacao]

    recuperacao = Grades::ResultadoAnual.call([ 5, 5, 5, 5 ])
    assert_equal :recuperacao, recuperacao[:resultado]
    assert_equal BigDecimal("5.0"), recuperacao[:media]
    assert_equal BigDecimal("5.0"), recuperacao[:nota_recuperacao]
  end

  test "media que nem 10 na recuperacao alcanca fica reprovada" do
    resultado = Grades::ResultadoAnual.call([ 1, 1, 1, 1 ])

    assert_equal :reprovado, resultado[:resultado]
    assert_nil resultado[:nota_recuperacao]
    assert_operator Grades::ResultadoAnual.nota_necessaria(resultado[:media]), :>, 10
  end

  test "ano incompleto continua em andamento" do
    resultado = Grades::ResultadoAnual.call([ 8.7, nil, nil, nil ])

    assert_equal :em_andamento, resultado[:resultado]
    assert_equal BigDecimal("8.7"), resultado[:media]
    assert_nil resultado[:nota_recuperacao]
  end
end
