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

const tela = require("./ler-notas").telaDeHtml(fs.readFileSync(path.join(__dirname, "../../test/fixtures/files/siage_copiar_notas.html"), "utf8"));
const { resumoDaCopia } = require("./ler-notas");
if (!tela.ok) erros.push(tela.error || "tela");
if (tela.bimester !== 1 || tela.recuperacao_final) erros.push(`periodo: ${tela.bimester}`);
if (!tela.filtrada) erros.push("filtro preenchido deveria impedir a copia");
const maria = (tela.rows || []).find((item) => item.name === "MARIA SILVA");
if (!maria) erros.push("maria ausente");
else {
  if (maria.unit1_score !== "7,5") erros.push(`7,5: ${JSON.stringify(maria.unit1_score)}`);
  if (maria.unit1_recovery !== "") erros.push(`vazio: ${JSON.stringify(maria.unit1_recovery)}`);
  if (maria.unit2_score !== "0,0") erros.push(`zero: ${JSON.stringify(maria.unit2_score)}`);
  if (maria.name !== "MARIA SILVA") erros.push(`remanejado: ${JSON.stringify(maria.name)}`);
}
const resumo = resumoDaCopia({ bimester: 1, componente: "Química", turma: "2ª F", rows: tela.rows || [] });
if (resumo !== "1º bimestre · Química · 2ª F · 2 alunos · 1 com média") erros.push(`resumo: ${resumo}`);
const limpa = require("./ler-notas").telaDeHtml(fs.readFileSync(path.join(__dirname, "../../test/fixtures/files/siage_copiar_notas.html"), "utf8").replace('value="Maria"', 'value=""'));
if (limpa.filtrada) erros.push("filtro vazio nao deveria bloquear");
const final = require("./ler-notas").telaDeHtml(fs.readFileSync(path.join(__dirname, "../../test/fixtures/files/siage_copiar_notas.html"), "utf8").replace("1º Período", "Recuperação Final"));
if (!final.recuperacao_final || final.bimester) erros.push("recuperacao final deveria ficar de fora");

if (erros.length) {
  console.error(erros.join("\n"));
  process.exit(1);
}
console.log("ok");
