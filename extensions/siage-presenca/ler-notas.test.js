const fs = require("fs");
const path = require("path");
const { tabelaDeHtml } = require("./ler-notas");

const html = fs.readFileSync(path.join(__dirname, "../../test/fixtures/files/siage_tabela_notas.html"), "utf8");
const lido = tabelaDeHtml(html);
if (!lido.ok) {
  console.error(lido.error);
  process.exit(1);
}
const linha = lido.rows[0];
const erros = [];
if (linha.name !== "MARIA SILVA") erros.push(`nome: ${JSON.stringify(linha.name)}`);
if (linha.unit1_score !== "7,0") erros.push(`unit1: ${JSON.stringify(linha.unit1_score)}`);
if (linha.unit1_recovery !== "") erros.push(`rec1: ${JSON.stringify(linha.unit1_recovery)}`);
if (linha.unit2_score !== "0,0") erros.push(`unit2: ${JSON.stringify(linha.unit2_score)}`);
if (linha.unit2_recovery !== "") erros.push(`rec2: ${JSON.stringify(linha.unit2_recovery)}`);
if (linha.unit3_recovery !== "7,0") erros.push(`rec3: ${JSON.stringify(linha.unit3_recovery)}`);
if (linha.period_average !== "6,5") erros.push(`media: ${JSON.stringify(linha.period_average)}`);
if (lido.mais) erros.push("nao deveria avisar paginacao");

const semMedia = tabelaDeHtml(html.replace(/MÉDIA DO PERÍODO/g, "OUTRA COISA"));
if (semMedia.ok || !/MÉDIA DO PERÍODO/.test(semMedia.error || "")) erros.push(`cabecalho: ${semMedia.error}`);

const paginada = tabelaDeHtml(`${html}<p>1 - 1 de 38</p>`);
if (!paginada.mais) erros.push("deveria avisar que a tabela tem mais linhas");

if (erros.length) {
  console.error(erros.join("\n"));
  process.exit(1);
}
console.log("ok");
