require "test_helper"
require "open3"

class Siage::OfficialGradeTableTest < ActiveSupport::TestCase
  def load_fixtures(_config = ActiveRecord::Base)
    {}
  end

  test "le a tela de copiar notas com periodo, filtro, vazio, zero e remanejado" do
    html = file_fixture("siage_copiar_notas.html").read
    tela = Siage::OfficialGradeTable.screen(html)

    assert tela["ok"], tela["error"]
    assert_equal 1, tela["bimester"]
    assert_equal false, tela["recuperacao_final"]
    assert_equal true, tela["filtrada"]
    maria = tela["rows"].find { |linha| linha["name"] == "MARIA SILVA" }
    assert_equal "MARIA SILVA", maria["name"]
    assert_equal "7,5", maria["unit1_score"]
    assert_equal "", maria["unit1_recovery"]
    assert_equal "0,0", maria["unit2_score"]
    assert_equal "", maria["unit2_recovery"]
    assert_equal "7,5", maria["period_average"]
    joao = tela["rows"].find { |linha| linha["name"] == "JOAO SOUZA" }
    assert_equal "", joao["period_average"]
    assert_equal "1º bimestre · Química · 2ª F · 2 alunos · 1 com média",
                 Siage::OfficialGradeTable.resumo(bimester: tela["bimester"], componente: "Química", turma: "2ª F", rows: tela["rows"])

    limpa = Siage::OfficialGradeTable.screen(html.sub('value="Maria"', 'value=""'))
    assert_equal false, limpa["filtrada"]

    final = Siage::OfficialGradeTable.screen(html.sub("1º Período", "Recuperação Final"))
    assert_equal true, final["recuperacao_final"]
    assert_nil final["bimester"]
  end

  test "le virgula, vazio, zero e ignora a bolinha de remanejado" do
    html = file_fixture("siage_tabela_notas.html").read
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "MARIA SILVA", linha["name"]
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "", linha["unit1_recovery"]
    assert_equal "0,0", linha["unit2_score"]
    assert_equal "", linha["unit2_recovery"]
    assert_equal "7,0", linha["unit3_recovery"]
    assert_equal "6,5", linha["period_average"]
    assert_equal false, lido["mais"]

    sem_media = Siage::OfficialGradeTable.read(html.sub("MÉDIA DO PERÍODO", "OUTRA COISA"))
    assert_equal false, sem_media["ok"]
    assert_includes sem_media["error"], "MÉDIA DO PERÍODO"

    paginada = Siage::OfficialGradeTable.read("#{html}<p>1 - 1 de 38</p>")
    assert paginada["mais"]
  end

  test "separa nota e recuperacao quando o titulo da unidade traz os dois" do
    html = <<~HTML
      <table>
        <tr>
          <th rowspan="2">ESTUDANTES</th>
          <th colspan="2">1ª UNIDADE<div>NOTA</div><div>REC/REP</div></th>
          <th colspan="2">2ª UNIDADE<div>NOTA</div><div>REC/REP</div></th>
          <th colspan="2">3ª UNIDADE<div>NOTA</div><div>REC/REP</div></th>
          <th rowspan="2">REC GLOBAL<div>NOTA</div></th>
          <th rowspan="2">MÉDIA DO PERÍODO<div>NOTA</div></th>
        </tr>
        <tr>
          <td>ALERRANDRO VITOR DA SILVA ALVES</td>
          <td><input value="7,0"></td>
          <td><input value=""></td>
          <td><input value="10,0"></td>
          <td></td>
          <td><input value="0,0"></td>
          <td><input value=""></td>
          <td></td>
          <td><input value="5,7"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "ALERRANDRO VITOR DA SILVA ALVES", linha["name"]
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "", linha["unit1_recovery"]
    assert_equal "10,0", linha["unit2_score"]
    assert_equal "0,0", linha["unit3_score"]
    assert_equal "5,7", linha["period_average"]
  end

  test "alinha o segundo cabecalho quando estudantes ocupa duas linhas" do
    html = <<~HTML
      <table>
        <tr>
          <th rowspan="2">ESTUDANTES</th>
          <th colspan="2">1ª UNIDADE</th>
          <th colspan="2">2ª UNIDADE</th>
          <th colspan="2">3ª UNIDADE</th>
          <th rowspan="2">REC GLOBAL</th>
          <th rowspan="2">MÉDIA DO PERÍODO</th>
        </tr>
        <tr>
          <th>NOTA</th><th>REC/REP</th>
          <th>NOTA</th><th>REC/REP</th>
          <th>NOTA</th><th>REC/REP</th>
        </tr>
        <tr>
          <td>ALLAN SEVERINO MARINHO DOS SANTOS</td>
          <td><input value="7,0"></td>
          <td></td>
          <td><input value="10,0"></td>
          <td></td>
          <td><input value="8,0"></td>
          <td></td>
          <td></td>
          <td><input value="8,3"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "", linha["unit1_recovery"]
    assert_equal "8,0", linha["unit3_score"]
    assert_equal "8,3", linha["period_average"]
  end

  test "le o corpo quando o cabecalho esta em outra tabela" do
    html = <<~HTML
      <table>
        <tr>
          <th rowspan="2">ESTUDANTES</th>
          <th colspan="2">1ª UNIDADE</th>
          <th colspan="2">2ª UNIDADE</th>
          <th colspan="2">3ª UNIDADE</th>
          <th rowspan="2">REC GLOBAL</th>
          <th rowspan="2">MÉDIA DO PERÍODO</th>
        </tr>
        <tr>
          <th>NOTA</th><th>REC/REP</th>
          <th>NOTA</th><th>REC/REP</th>
          <th>NOTA</th><th>REC/REP</th>
        </tr>
      </table>
      <table>
        <tr>
          <td>ALLAN SEVERINO MARINHO DOS SANTOS</td>
          <td><input value="7,0"></td>
          <td></td>
          <td><input value="10,0"></td>
          <td></td>
          <td><input value="8,0"></td>
          <td></td>
          <td></td>
          <td><input value="8,3"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    assert_equal "8,3", lido["rows"].first["period_average"]
    assert_equal "7,0", lido["rows"].first["unit1_score"]
  end

  test "a coluna da esquerda da unidade e a nota mesmo quando o titulo so diz recuperacao" do
    html = <<~HTML
      <table>
        <tr>
          <th>ESTUDANTES</th>
          <th colspan="2">1ª UNIDADE REC/REP</th>
          <th colspan="2">2ª UNIDADE REC/REP</th>
          <th colspan="2">3ª UNIDADE REC/REP</th>
          <th>REC GLOBAL</th>
          <th>MÉDIA DO PERÍODO</th>
        </tr>
        <tr>
          <td>ALERRANDRO VITOR DA SILVA ALVES</td>
          <td>NOTA<input value="7,0"></td>
          <td>REC/REP<input value="6,0"></td>
          <td>NOTA<input value="10,0"></td>
          <td>REC/REP</td>
          <td>NOTA<input value="0,0"></td>
          <td>REC/REP</td>
          <td></td>
          <td><input value="5,7"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "ALERRANDRO VITOR DA SILVA ALVES", linha["name"]
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "6,0", linha["unit1_recovery"]
    assert_equal "0,0", linha["unit3_score"]
    assert_equal "5,7", linha["period_average"]
  end

  test "le nota e recuperacao dentro da mesma celula da unidade" do
    html = <<~HTML
      <table>
        <tr>
          <th>ESTUDANTES</th>
          <th>1ª UNIDADE</th>
          <th>2ª UNIDADE</th>
          <th>3ª UNIDADE</th>
          <th>REC GLOBAL</th>
          <th>MÉDIA DO PERÍODO</th>
        </tr>
        <tr>
          <td>ALERRANDRO VITOR DA SILVA ALVES</td>
          <td><div>NOTA</div><input value="7,0"><div>REC/REP</div><input value=""></td>
          <td><div>NOTA</div><input value="10,0"><div>REC/REP</div><input value=""></td>
          <td><div>NOTA</div><input value="0,0"><div>REC/REP</div><input value=""></td>
          <td><div>NOTA</div><input value=""></td>
          <td><div>NOTA</div><input value="5,7"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "ALERRANDRO VITOR DA SILVA ALVES", linha["name"]
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "", linha["unit1_recovery"]
    assert_equal "10,0", linha["unit2_score"]
    assert_equal "0,0", linha["unit3_score"]
    assert_equal "5,7", linha["period_average"]
  end

  test "le nota e recuperacao quando o corpo tem uma celula para cada uma" do
    html = <<~HTML
      <table>
        <tr>
          <th>ESTUDANTES</th>
          <th>1ª UNIDADE</th>
          <th>2ª UNIDADE</th>
          <th>3ª UNIDADE</th>
          <th>REC GLOBAL</th>
          <th>MÉDIA DO PERÍODO</th>
        </tr>
        <tr>
          <td>ALLAN SEVERINO MARINHO DOS SANTOS</td>
          <td>NOTA<input value="7,0"></td>
          <td>REC/REP<input value=""></td>
          <td>NOTA<input value="10,0"></td>
          <td>REC/REP</td>
          <td>NOTA<input value="8,0"></td>
          <td>REC/REP</td>
          <td>NOTA</td>
          <td>NOTA<input value="8,3"></td>
        </tr>
      </table>
    HTML
    lido = Siage::OfficialGradeTable.read(html)
    assert lido["ok"], lido["error"]
    linha = lido["rows"].first
    assert_equal "7,0", linha["unit1_score"]
    assert_equal "", linha["unit1_recovery"]
    assert_equal "8,0", linha["unit3_score"]
    assert_equal "", linha["unit3_recovery"]
    assert_equal "8,3", linha["period_average"]
  end

  test "o leitor da extensao concorda com a tabela de exemplo" do
    skip "Node não está instalado neste ambiente." unless node?

    _saida, erro, status = Open3.capture3("node", "extensions/siage-presenca/ler-notas.test.js", chdir: Rails.root.to_s)
    assert status.success?, erro
  end

  private

  def node?
    system("node", "-e", "process.exit(0)", out: File::NULL, err: File::NULL)
  end
end