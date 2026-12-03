(function (root, factory) {
  const api = factory();
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.SiageLerNotas = api;
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  const ESPERADOS = [
    ["name", "ESTUDANTES"],
    ["unit1_score", "1ª UNIDADE (NOTA)"],
    ["unit1_recovery", "1ª UNIDADE (REC/REP)"],
    ["unit2_score", "2ª UNIDADE (NOTA)"],
    ["unit2_recovery", "2ª UNIDADE (REC/REP)"],
    ["unit3_score", "3ª UNIDADE (NOTA)"],
    ["unit3_recovery", "3ª UNIDADE (REC/REP)"],
    ["global_recovery", "REC GLOBAL"],
    ["period_average", "MÉDIA DO PERÍODO"]
  ];

  function norm(s) {
    return String(s || "")
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, " ")
      .trim()
      .replace(/\s+/g, " ");
  }

  function papelDe(texto) {
    const t = norm(texto);
    if (!t) return null;
    if (/media do periodo/.test(t)) return "period_average";
    if (/rec global/.test(t)) return "global_recovery";
    if ((/estudante/.test(t) || /^aluno$/.test(t) || /nome do aluno/.test(t)) && !/unidade/.test(t)) return "name";
    const unidade = t.match(/\b([1-3])\s*(?:a|o)?\s*unidade\b/);
    if (!unidade) return null;
    const nota = t.lastIndexOf("nota");
    const rec = t.lastIndexOf("rec");
    if (nota >= 0 && nota > rec) return `unit${unidade[1]}_score`;
    return rec >= 0 ? `unit${unidade[1]}_recovery` : `unit${unidade[1]}_score`;
  }

  function expandirCelula(celula) {
    let span = Math.max(1, Number(celula.colspan) || 1);
    const texto = celula.texto || "";
    const t = norm(texto);
    const unidade = t.match(/\b([1-3])\s*(?:a|o)?\s*unidade/);
    if (unidade && t.includes("nota") && t.includes("rec")) {
      span = Math.max(span, 2);
      const titulo = `${unidade[1]}ª UNIDADE`;
      const notas = Math.floor(span / 2);
      return [...Array(notas).fill(`${titulo} NOTA`), ...Array(span - notas).fill(`${titulo} REC/REP`)];
    }
    return Array(span).fill(texto);
  }

  function textosDasColunas(linhas) {
    const ocupado = [];
    const colunas = [];
    linhas.forEach((celulas, linha) => {
      let indice = 0;
      celulas.forEach((celula) => {
        const rowspan = Math.max(1, Number(celula.rowspan) || 1);
        const rotulos = expandirCelula(celula);
        while (ocupado[linha] && ocupado[linha][indice]) indice += 1;
        rotulos.forEach((rotulo, deslocamento) => {
          const coluna = indice + deslocamento;
          for (let faixa = 0; faixa < rowspan; faixa += 1) {
            ocupado[linha + faixa] = ocupado[linha + faixa] || [];
            ocupado[linha + faixa][coluna] = true;
          }
          colunas[coluna] = colunas[coluna] || [];
          if (rotulo) colunas[coluna][linha] = rotulo;
        });
        indice += rotulos.length;
      });
    });
    return colunas.map((partes) => (partes || []).filter(Boolean).join(" "));
  }

  function completarPares(textos, papeis) {
    [1, 2, 3].forEach((numero) => {
      const nota = `unit${numero}_score`;
      const recuperacao = `unit${numero}_recovery`;
      const colunas = textos
        .map((texto, indice) => ({ indice, texto: norm(texto) }))
        .filter((item) => new RegExp(`\\b${numero}\\s*(?:a|o)?\\s*unidade`).test(item.texto));
      if (colunas.length < 2) return;
      if (papeis[nota] == null || papeis[nota] === papeis[recuperacao]) papeis[nota] = colunas[0].indice;
      if (papeis[recuperacao] == null || papeis[recuperacao] === papeis[nota]) papeis[recuperacao] = colunas[1].indice;
    });
  }

  function classificar(textos) {
    const papeis = {};
    textos.forEach((texto, indice) => {
      const papel = papelDe(texto);
      if (papel && papeis[papel] == null) papeis[papel] = indice;
    });
    completarPares(textos, papeis);
    [1, 2, 3].forEach((numero) => {
      const nota = `unit${numero}_score`;
      const recuperacao = `unit${numero}_recovery`;
      if (papeis[nota] != null && papeis[recuperacao] == null) papeis[recuperacao] = papeis[nota];
    });
    const faltando = ESPERADOS.filter(([papel]) => papeis[papel] == null).map(([, rotulo]) => rotulo);
    return { papeis, faltando };
  }

  function interpretar(cabecalhos, corpos) {
    const textos = textosDasColunas(cabecalhos);
    const { papeis, faltando } = classificar(textos);
    if (faltando.length) {
      const lidos = textos.map((texto) => texto || "vazio").join(" | ").slice(0, 400);
      return { ok: false, error: `Não achei o cabeçalho: ${faltando.join(", ")}. Lidos: ${lidos}`, rows: [] };
    }
    const rows = corpos.map((celulas) => (
      celulas.length > textos.length ? lerComSubcolunas(textos, celulas) : lerPorIndice(papeis, celulas)
    )).filter((linha) => linha.name && !/^estudantes$/.test(norm(linha.name)));
    return { ok: true, rows };
  }

  function valoresDa(celula) {
    if (celula.valores && celula.valores.length) return celula.valores.map((item) => String(item || "").replace(/\s+/g, " ").trim());
    if (celula.value != null) return [String(celula.value).replace(/\s+/g, " ").trim()];
    return [];
  }

  function ehRecuperacao(celula) {
    const t = norm(celula && celula.texto);
    return /rec/.test(t) && !/nota/.test(t);
  }

  function lerPorIndice(papeis, celulas) {
    const linha = {};
    ESPERADOS.forEach(([papel]) => {
      const unidade = papel.match(/^unit(\d)_(score|recovery)$/);
      if (unidade && papeis[`unit${unidade[1]}_score`] === papeis[`unit${unidade[1]}_recovery`]) {
        const vals = valoresDa(celulas[papeis[`unit${unidade[1]}_score`]] || {});
        linha[papel] = vals[unidade[2] === "score" ? 0 : 1] || "";
        return;
      }
      const celula = celulas[papeis[papel]] || { texto: "", value: null };
      linha[papel] = papel === "name" ? limparNome(celula.texto) : valorCelula(celula);
    });
    return linha;
  }

  function lerComSubcolunas(textos, celulas) {
    const linha = {
      name: "", unit1_score: "", unit1_recovery: "", unit2_score: "", unit2_recovery: "",
      unit3_score: "", unit3_recovery: "", global_recovery: "", period_average: ""
    };
    let indice = 0;
    textos.forEach((texto) => {
      const papel = papelDe(texto);
      if (!papel || indice >= celulas.length) return;
      if (papel === "name") {
        linha.name = limparNome(celulas[indice].texto);
        indice += 1;
        return;
      }
      if (/^unit\d_score$/.test(papel)) {
        const rec = papel.replace("_score", "_recovery");
        const atual = celulas[indice];
        const proxima = celulas[indice + 1];
        const vals = valoresDa(atual);
        if (vals.length >= 2) {
          linha[papel] = vals[0];
          linha[rec] = vals[1];
          indice += 1;
        } else if (proxima && ehRecuperacao(proxima) && !ehRecuperacao(atual)) {
          linha[papel] = vals.length ? vals[0] : valorCelula(atual);
          linha[rec] = valorCelula(proxima);
          indice += 2;
        } else {
          linha[papel] = vals.length ? vals[0] : valorCelula(atual);
          indice += 1;
        }
        return;
      }
      if (/^unit\d_recovery$/.test(papel)) {
        if (!linha[papel]) {
          linha[papel] = valorCelula(celulas[indice]);
          indice += 1;
        }
        return;
      }
      linha[papel] = valorCelula(celulas[indice]);
      indice += 1;
    });
    return linha;
  }

  function limparNome(texto) {
    return String(texto || "").replace(/\s+/g, " ").trim();
  }

  function valorCelula(celula) {
    if (celula.value != null) return String(celula.value).replace(/\s+/g, " ").trim();
    const texto = String(celula.texto || "").replace(/\s+/g, " ").trim();
    if (/^(nota|rec\/?\s*rep)$/i.test(texto)) return "";
    return texto.replace(/^(nota|rec\/?\s*rep)\b\s*/i, "");
  }

  function celulaDoNo(no) {
    const copia = no.cloneNode(true);
    copia.querySelectorAll("svg, img, i, button, [title*='emanejado' i], [aria-label*='emanejado' i]").forEach((el) => el.remove());
    const inputs = [...no.querySelectorAll("input, textarea")].filter((input) => !/^(hidden|checkbox|radio)$/i.test(input.getAttribute("type") || ""));
    return {
      colspan: Number(no.colSpan || no.getAttribute("colspan") || 1),
      rowspan: Number(no.rowSpan || no.getAttribute("rowspan") || 1),
      texto: limparNome(copia.innerText || copia.textContent || ""),
      value: inputs.length ? inputs[0].value : null,
      valores: inputs.map((input) => input.value)
    };
  }

  function linhasDaTabela(tabela) {
    const linhas = [...tabela.querySelectorAll(":scope > thead > tr, :scope > tbody > tr, :scope > tfoot > tr, :scope > tr")];
    return linhas.map((tr) => [...tr.children].filter((el) => /^(TH|TD)$/.test(el.tagName)).map(celulaDoNo));
  }

  function pareceAluno(celulas) {
    if (celulas.some((celula) => celula.value != null)) return true;
    const primeiro = norm(celulas[0] && celulas[0].texto);
    if (!primeiro || /unidade|media do periodo|rec global|nota|rec/.test(primeiro)) return false;
    if (/^(estudantes|estudante|aluno|nome do aluno)$/.test(primeiro)) return false;
    return primeiro.split(" ").length >= 2;
  }

  function separar(linhas) {
    const cabecalhos = [];
    const corpos = [];
    let cabecalho = true;
    linhas.forEach((celulas) => {
      if (!celulas.length) return;
      if (cabecalho && !pareceAluno(celulas) && celulas.some((celula) => /estudante|unidade|media|rec/i.test(norm(celula.texto)))) {
        cabecalhos.push(celulas);
        return;
      }
      cabecalho = false;
      corpos.push(celulas);
    });
    return { cabecalhos, corpos };
  }

  function lerTabelaDeNotas(raiz) {
    const tabelas = [...raiz.querySelectorAll("table")];
    const tabela = tabelas.find((item) => {
      const textos = linhasDaTabela(item).flat().map((celula) => norm(celula.texto));
      return textos.some((texto) => /unidade/.test(texto)) && textos.some((texto) => /estudante/.test(texto));
    });
    if (!tabela) return { ok: false, error: "Não achei a tabela de notas.", rows: [] };
    const partes = separar(linhasDaTabela(tabela));
    let lido = interpretar(partes.cabecalhos, partes.corpos);
    if (lido.ok && !lido.rows.length) {
      const colunas = Math.max(...Object.values(classificar(textosDasColunas(partes.cabecalhos)).papeis)) + 1;
      const corpo = tabelas.find((item) => {
        if (item === tabela) return false;
        return linhasDaTabela(item).some((celulas) => celulas.length >= colunas - 1 && celulas.some((celula) => celula.value != null || /\d/.test(celula.texto || "")));
      });
      if (corpo) lido = interpretar(partes.cabecalhos, separar(linhasDaTabela(corpo)).corpos);
    }
    lido.mais = temMaisLinhas(raiz, lido.rows.length);
    return lido;
  }

  function temMaisLinhas(raiz, lidas) {
    const texto = raiz.body ? raiz.body.innerText : (raiz.innerText || raiz.textContent || "");
    const marca = String(texto).match(/(\d+)\s*[-–]\s*(\d+)\s+de\s+(\d+)/i);
    return !!(marca && Number(marca[3]) > lidas);
  }

  function periodoDe(texto) {
    const trecho = String(texto || "").replace(/\s+/g, " ");
    const marca = trecho.match(/per[ií]odo:\s*(recupera\S*(?:\s+final)?|\d+\s*º?\s*(?:per[ií]odo|bimestre))/i);
    const bruto = marca ? marca[1] : "";
    if (/recuperacao final/.test(norm(bruto))) return { bimester: null, recuperacao_final: true };
    const numero = Number((bruto.match(/\d+/) || [])[0]);
    return { bimester: numero >= 1 && numero <= 4 ? numero : null, recuperacao_final: false };
  }

  function valorDoInput(tag) {
    return ((String(tag || "").match(/\bvalue=["']([^"']*)["']/i) || [])[1] || "").trim();
  }

  function filtroDeHtml(html) {
    const semTabela = String(html).replace(/<table\b[\s\S]*?<\/table>/gi, " ");
    const labels = [...semTabela.matchAll(/<label\b([^>]*)>([\s\S]*?)<\/label>/gi)];
    for (const label of labels) {
      if (norm(label[2].replace(/<[^>]+>/g, " ")) !== "estudante") continue;
      const forId = (label[1].match(/\bfor=["']([^"']+)["']/i) || [])[1];
      let tag = "";
      if (forId) {
        const idRe = new RegExp(`\\bid=["']${forId.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}["']`, "i");
        const achado = [...semTabela.matchAll(/<input\b[^>]*>/gi)].find((item) => idRe.test(item[0]));
        tag = achado ? achado[0] : "";
      }
      if (!tag) {
        const depois = semTabela.slice(label.index + label[0].length);
        tag = (depois.match(/<input\b[^>]*>/i) || [])[0] || "";
      }
      if (valorDoInput(tag)) return true;
    }
    return [...semTabela.matchAll(/<input\b[^>]*>/gi)].some((item) => {
      const rotulo = norm(`${(item[0].match(/\bplaceholder=["']([^"']*)["']/i) || [])[1] || ""} ${(item[0].match(/\baria-label=["']([^"']*)["']/i) || [])[1] || ""}`);
      return rotulo === "estudante" && valorDoInput(item[0]);
    });
  }

  function resumoDaCopia(dados) {
    const rows = dados.rows || [];
    const comMedia = rows.filter((linha) => String(linha.period_average || "").trim()).length;
    const alunos = rows.length === 1 ? "1 aluno" : `${rows.length} alunos`;
    return `${dados.bimester}º bimestre · ${dados.componente || "componente"} · ${dados.turma || "turma"} · ${alunos} · ${comMedia} com média`;
  }

  function telaDeHtml(html) {
    const lido = tabelaDeHtml(html);
    const texto = String(html).replace(/<script[\s\S]*?<\/script>/gi, " ").replace(/<[^>]+>/g, " ");
    return Object.assign({}, lido, periodoDe(texto), { filtrada: filtroDeHtml(html) });
  }

  function tabelaDeHtml(html) {
    const tabela = String(html).match(/<table\b[\s\S]*?<\/table>/i);
    if (!tabela) return { ok: false, error: "Não achei a tabela de notas.", rows: [] };
    const linhas = [...tabela[0].matchAll(/<tr\b[\s\S]*?<\/tr>/gi)].map((achado) => {
      return [...achado[0].matchAll(/<t([hd])\b([^>]*)>([\s\S]*?)<\/t\1>/gi)].map((celula) => {
        const attrs = celula[2] || "";
        const interno = celula[3] || "";
        const colspan = Number((attrs.match(/colspan=["']?(\d+)/i) || [])[1] || 1);
        const rowspan = Number((attrs.match(/rowspan=["']?(\d+)/i) || [])[1] || 1);
        const inputs = [...interno.matchAll(/<input\b([^>]*)>/gi)].filter((achado) => !/\btype=["']?(hidden|checkbox|radio)/i.test(achado[1]));
        const valores = inputs.map((achado) => {
          const encontrado = achado[1].match(/\bvalue=["']([^"']*)["']/i);
          return encontrado ? encontrado[1] : "";
        });
        const value = valores.length ? valores[0] : null;
        const semAviso = interno.replace(/<[^>]*remanejado[^>]*>[\s\S]*?<\/[a-z0-9]+>/gi, " ");
        const texto = semAviso.replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
        return { colspan, rowspan, texto, value, valores };
      });
    });
    const lido = interpretar(...Object.values(separar(linhas)));
    lido.mais = temMaisLinhas({ textContent: html }, lido.rows.length);
    return lido;
  }

  return { lerTabelaDeNotas, tabelaDeHtml, telaDeHtml, periodoDe, resumoDaCopia, classificar, textosDasColunas };
});
