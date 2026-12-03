require "test_helper"

class Siage::GradePathTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "escolhe o botão de ação da turma e deixa o lápis" do
    html = file_fixture("siage_lista_turmas.html").read
    escolha = Siage::GradePath.action(html, turma: "2ª F", componente: "Química")

    assert escolha["ok"]
    assert_match(/visualizar/i, escolha["title"])
    refute_match(/pencil|editar/i, escolha["title"])
  end

  test "escolhe a aba Registro de Avaliações" do
    html = file_fixture("siage_visualizar_turma.html").read
    escolha = Siage::GradePath.tab(html)

    assert escolha["ok"]
    assert_equal "Registro de Avaliações", escolha["title"]
  end

  test "escolhe a lupa do bimestre e nunca a recuperação final" do
    html = file_fixture("siage_registro_avaliacoes.html").read
    escolha = Siage::GradePath.lupa(html, bimester: 3)

    assert escolha["ok"]
    assert_match(/3/, escolha["periodo"])
    assert_match(/search|visualizar/i, escolha["title"])
    refute_match(/pencil|editar/i, escolha["title"])

    recuperacao = Siage::GradePath.lupa(html, bimester: 9)
    assert_equal false, recuperacao["ok"]
  end

  test "o quarto bimestre só tem lápis e a lupa não é escolhida" do
    html = file_fixture("siage_registro_avaliacoes.html").read
    escolha = Siage::GradePath.lupa(html, bimester: 4)

    assert_equal false, escolha["ok"]
    assert_match "lupa", escolha["error"]
  end
end
