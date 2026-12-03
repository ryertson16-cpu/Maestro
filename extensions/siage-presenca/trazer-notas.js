(() => {
  if (window.__siageTrazerNotas) return;
  window.__siageTrazerNotas = true;

  const ESPERA_BIMESTRE = 30 * 60 * 1000;
  const norm = (s) => String(s || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim().replace(/\s+/g, " ");
  const esperar = (ms) => new Promise((r) => setTimeout(r, ms));

  function ehTelaDeNotas() {
    const t = (document.body?.innerText || "").slice(0, 5000);
    return /1[ªa]\s*unidade/i.test(t) && /rec\s*\/?\s*rep/i.test(t);
  }

  function ehListaDeAvaliacoes() {
    if (ehTelaDeNotas()) return false;
    const t = norm((document.body?.innerText || "").slice(0, 8000));
    return /tipo de avaliacoes/.test(t) && /periodo/.test(t) && /notas lancadas|pendente lancamento|situacao do registro/.test(t);
  }

  function turmaIdDaPagina() {
    return (location.pathname.match(/\/turma\/([0-9a-f-]{8,})/i) || [])[1] || "";
  }

  function campoDaPagina(re) {
    const m = (document.body?.innerText || "").match(re);
    return m ? m[1].replace(/\s+/g, " ").trim().slice(0, 80) : "";
  }

  function bimestreDoTexto(texto) {
    const t = norm(texto);
    if (/recuperacao final/.test(t)) return null;
    const m = t.match(/\b([1-4])\s*(?:o|bimestre)\b/) || t.match(/\b([1-4])\s*bimestre\b/);
    return m ? Number(m[1]) : null;
  }

  function bimestreDaLinha(linha) {
    const texto = linha.innerText || "";
    if (/recupera[cç][aã]o final/i.test(texto)) return null;
    const celula = [...linha.querySelectorAll("td")].map((td) => td.innerText || "").find((item) => bimestreDoTexto(item));
    return bimestreDoTexto(celula || texto);
  }

  function abreNotas(alvo) {
    const rotulo = norm(`${alvo.getAttribute("aria-label") || ""} ${alvo.getAttribute("title") || ""} ${alvo.innerText || ""} ${alvo.className || ""}`);
    if (/visualizar|editar|lupa/.test(rotulo)) return true;
    if (/salvar|lancar|excluir|apagar/.test(rotulo)) return false;
    return !!(alvo.querySelector("svg, i, img") && (alvo.innerText || "").trim().length < 12);
  }

  document.addEventListener("click", (event) => {
    if (!ehListaDeAvaliacoes()) return;
    const alvo = event.target.closest("button, a");
    if (!alvo || !abreNotas(alvo)) return;
    const linha = alvo.closest("tr");
    if (!linha) return;
    const bimester = bimestreDaLinha(linha);
    if (!bimester) return;
    chrome.storage.session.set({
      maestroNotasContexto: {
        bimester,
        siage_turma_id: turmaIdDaPagina(),
        componente: campoDaPagina(/componente(?:\s+curricular)?\s*[:\-]\s*([^\n]+)/i),
        turma: campoDaPagina(/turma\s*[:\-]\s*([^\n]+)/i),
        at: Date.now()
      }
    }).catch(() => {});
  }, true);

  function painel() {
    let caixa = document.getElementById("siage-trazer-notas");
    if (caixa) return caixa;
    caixa = document.createElement("div");
    caixa.id = "siage-trazer-notas";
    caixa.style.cssText = "position:fixed;left:16px;bottom:16px;z-index:2147483646;width:340px;background:#fff;color:#20263d;border:1px solid rgba(91,75,219,.18);border-radius:18px;box-shadow:0 14px 32px rgba(91,75,219,.12);font:13px Inter,system-ui,sans-serif;padding:14px";
    document.body.appendChild(caixa);
    return caixa;
  }

  function desenhar(html) {
    const caixa = painel();
    caixa.innerHTML = html;
    return caixa;
  }

  function botao(rotulo, id) {
    return `<button type="button" id="${id}" style="width:100%;margin-top:8px;padding:10px;border:0;border-radius:12px;background:#5b4bdb;color:#fff;font-weight:600;cursor:pointer">${rotulo}</button>`;
  }

  function botaoSecundario(rotulo, id) {
    return `<button type="button" id="${id}" style="width:100%;margin-top:8px;padding:10px;border:1px solid #5b4bdb;border-radius:12px;background:#fff;color:#5b4bdb;font-weight:600;cursor:pointer">${rotulo}</button>`;
  }

  function escapar(texto) {
    return String(texto || "").replace(/[&<>"]/g, (caractere) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[caractere]));
  }

  function versao() {
    try { return chrome.runtime.getManifest().version; } catch (e) { return "?"; }
  }

  function mensagem(texto, erro) {
    desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:8px 0;color:${erro ? "#9f1239" : "#20263d"};line-height:1.4">${texto}</p>`);
  }

  function proximaPagina() {
    return [...document.querySelectorAll("button, a")].find((el) => {
      const rotulo = norm(`${el.getAttribute("aria-label") || ""} ${el.className || ""}`);
      if (/salvar|lancar/.test(rotulo)) return false;
      if (el.disabled || el.getAttribute("aria-disabled") === "true" || el.classList.contains("p-disabled")) return false;
      return /p-paginator-next|proxima pagina|next page/.test(rotulo);
    });
  }

  const acumulado = [];

  async function lerTodas() {
    acumulado.length = 0;
    const fim = Date.now() + 15000;
    const vistas = new Set();
    let aviso = "";
    while (Date.now() < fim && vistas.size < 20) {
      const lido = window.SiageLerNotas.lerTabelaDeNotas(document);
      if (!lido.ok) return lido;
      const chave = lido.rows.map((linha) => linha.name).join("|");
      if (vistas.has(chave)) break;
      vistas.add(chave);
      lido.rows.forEach((linha) => {
        if (!acumulado.some((item) => item.name === linha.name)) acumulado.push(linha);
      });
      const botaoProximo = proximaPagina();
      if (!botaoProximo) {
        if (lido.mais && acumulado.length < totalDeclarado()) aviso = "a tabela tem mais linhas do que as lidas";
        break;
      }
      botaoProximo.click();
      await esperar(800);
    }
    if (Date.now() >= fim) aviso = aviso || "a tabela tem mais linhas do que as lidas";
    return { ok: true, rows: acumulado.slice(), aviso };
  }

  function totalDeclarado() {
    const marca = (document.body?.innerText || "").match(/(\d+)\s*[-–]\s*(\d+)\s+de\s+(\d+)/i);
    return marca ? Number(marca[3]) : 0;
  }

  async function credenciais() {
    const local = await chrome.storage.local.get(["handoff", "gradeHandoff", "rosterHandoff"]);
    const origem = local.handoff || local.gradeHandoff || local.rosterHandoff || {};
    return { token: origem.token || "", origin: origem.origin || "" };
  }

  async function enviar(leitura, contexto) {
    const cred = await credenciais();
    return await new Promise((resolve) => {
      const timer = setTimeout(() => resolve({ ok: false, error: "O Maestro não respondeu a tempo." }), 20000);
      try {
        chrome.runtime.sendMessage({
          tipo: "maestro-notas-oficiais",
          origin: cred.origin,
          token: cred.token,
          siage_turma_id: contexto.siage_turma_id || turmaIdDaPagina(),
          componente: contexto.componente || campoDaPagina(/componente(?:\s+curricular)?\s*[:\-]\s*([^\n]+)/i),
          turma: contexto.turma || campoDaPagina(/turma\s*[:\-]\s*([^\n]+)/i),
          bimester: contexto.bimester,
          rows: leitura.rows
        }, (resposta) => {
          clearTimeout(timer);
          if (chrome.runtime.lastError) resolve({ ok: false, error: "A extensão não conseguiu falar com o Maestro." });
          else resolve(resposta || { ok: false, error: "O Maestro não respondeu." });
        });
      } catch (e) {
        clearTimeout(timer);
        resolve({ ok: false, error: "A extensão não conseguiu falar com o Maestro." });
      }
    });
  }

  function filtroPreenchido() {
    const labels = [...document.querySelectorAll("label")].filter((label) => norm(label.textContent) === "estudante");
    for (const label of labels) {
      let input = label.htmlFor ? document.getElementById(label.htmlFor) : null;
      if (!input) input = label.querySelector("input, textarea");
      if (!input) {
        let no = label.nextElementSibling;
        for (let passo = 0; passo < 4 && no; passo += 1, no = no.nextElementSibling) {
          if (/^(INPUT|TEXTAREA)$/.test(no.tagName)) {
            input = no;
            break;
          }
          const interno = no.querySelector && no.querySelector("input, textarea");
          if (interno && !interno.closest("table")) {
            input = interno;
            break;
          }
        }
      }
      if (input && String(input.value || "").trim()) return true;
    }
    return [...document.querySelectorAll("input, textarea")].some((input) => {
      const rotulo = norm(input.getAttribute("placeholder") || input.getAttribute("aria-label") || "");
      return rotulo === "estudante" && String(input.value || "").trim();
    });
  }

  function serieLetra(texto) {
    const marca = norm(texto).match(/(\d+)\s*(?:a|o)?\s*(?:serie)?\s*-?\s*([a-z])/);
    return marca ? `${marca[1]}${marca[2]}` : "";
  }

  function contextoDaPagina(bimester) {
    return {
      bimester,
      siage_turma_id: turmaIdDaPagina(),
      componente: campoDaPagina(/componente(?:\s+curricular)?\s*[:\-]\s*([^\n]+)/i),
      turma: campoDaPagina(/\bturma\s*[:\-]\s*([^\n]+)/i)
    };
  }

  async function contextoDaTela(bimester) {
    const pagina = contextoDaPagina(bimester);
    let guardado = null;
    try { guardado = (await chrome.storage.session.get("maestroNotasContexto")).maestroNotasContexto; } catch (e) {}
    const fresco = guardado && Date.now() - Number(guardado.at || 0) <= ESPERA_BIMESTRE;
    const mesmaTurma = !pagina.siage_turma_id || !guardado?.siage_turma_id || guardado.siage_turma_id === pagina.siage_turma_id;
    if (!fresco || !mesmaTurma) return pagina;
    return {
      bimester,
      siage_turma_id: pagina.siage_turma_id || guardado.siage_turma_id || "",
      componente: pagina.componente || guardado.componente || "",
      turma: pagina.turma || guardado.turma || ""
    };
  }

  function filtrarVinculos(vinculos, base) {
    const serie = serieLetra(base.turma);
    const comp = norm(base.componente);
    return vinculos.filter((item) => {
      const mesmoComponente = !comp || !norm(item.componente) || norm(item.componente) === comp;
      if (base.siage_turma_id) return item.siage_turma_id === base.siage_turma_id && mesmoComponente;
      return !!(serie && serieLetra(item.turma) === serie && mesmoComponente);
    });
  }

  function mesclar(base, vinculo) {
    return {
      bimester: base.bimester,
      siage_turma_id: vinculo.siage_turma_id || base.siage_turma_id || "",
      componente: vinculo.componente || base.componente || "",
      turma: vinculo.turma || base.turma || ""
    };
  }

  function jsonDaLeitura(leitura, contexto) {
    return JSON.stringify({
      siage_turma_id: contexto.siage_turma_id || "",
      componente: contexto.componente || "",
      bimester: contexto.bimester,
      rows: leitura.rows
    }, null, 2);
  }

  function copiarTexto(texto) {
    const area = document.createElement("textarea");
    area.value = texto;
    area.setAttribute("readonly", "");
    area.style.position = "fixed";
    area.style.left = "-9999px";
    document.body.appendChild(area);
    area.select();
    let ok = false;
    try { ok = document.execCommand("copy"); } catch (e) { ok = false; }
    area.remove();
    return ok;
  }

  async function vinculosDoMaestro() {
    const cred = await credenciais();
    return await new Promise((resolve) => {
      const timer = setTimeout(() => resolve({ ok: false, error: "O Maestro não respondeu a tempo." }), 20000);
      try {
        chrome.runtime.sendMessage({ tipo: "maestro-vinculos", origin: cred.origin, token: cred.token }, (resposta) => {
          clearTimeout(timer);
          if (chrome.runtime.lastError) resolve({ ok: false, error: "A extensão não conseguiu falar com o Maestro." });
          else resolve(resposta || { ok: false, error: "O Maestro não respondeu." });
        });
      } catch (e) {
        clearTimeout(timer);
        resolve({ ok: false, error: "A extensão não conseguiu falar com o Maestro." });
      }
    });
  }

  async function resolverTurma(base) {
    const lista = await vinculosDoMaestro();
    if (!lista.ok) {
      if (base.siage_turma_id) return { contexto: base };
      return { escolher: true, vinculos: [], erro: lista.error, contexto: base };
    }
    const vinculos = lista.vinculos || [];
    const candidatos = filtrarVinculos(vinculos, base);
    if (candidatos.length === 1) return { contexto: mesclar(base, candidatos[0]) };
    return { escolher: true, vinculos, contexto: base };
  }

  function mostrarFalha(erro, json) {
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:8px 0;color:#9f1239;line-height:1.4">${escapar(erro)}</p><p style="margin:0;color:#707891">Cole este JSON no Modo avançado de Notas oficiais.</p>${botao("Copiar JSON", "siage-copiar-json")}${botaoSecundario("Cancelar", "siage-cancelar-notas")}`);
    caixa.querySelector("#siage-copiar-json").onclick = () => {
      const botaoCopia = caixa.querySelector("#siage-copiar-json");
      if (copiarTexto(json)) botaoCopia.textContent = "JSON copiado";
      else botaoCopia.textContent = "Não consegui copiar";
    };
    caixa.querySelector("#siage-cancelar-notas").onclick = () => painelInicial();
  }

  function mostrarResumo(leitura, contexto) {
    const resumo = window.SiageLerNotas.resumoDaCopia({
      bimester: contexto.bimester,
      componente: contexto.componente,
      turma: contexto.turma,
      rows: leitura.rows
    });
    const extra = leitura.aviso ? `<p style="color:#9f1239">${escapar(leitura.aviso)}</p>` : "";
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:8px 0;line-height:1.4">${escapar(resumo)}</p>${extra}${botao("Enviar para o Maestro", "siage-enviar-notas")}${botaoSecundario("Cancelar", "siage-cancelar-notas")}`);
    caixa.querySelector("#siage-cancelar-notas").onclick = () => painelInicial();
    caixa.querySelector("#siage-enviar-notas").onclick = async () => {
      mensagem("Enviando…");
      const resposta = await enviar(leitura, contexto);
      if (!resposta || !resposta.ok) {
        mostrarFalha(resposta && resposta.error ? resposta.error : "Não consegui enviar as notas.", jsonDaLeitura(leitura, contexto));
        return;
      }
      mensagem("Abri a conferência no Maestro. Nada foi gravado ainda.");
    };
  }

  function pedirTurma(vinculos, leitura, base) {
    if (!vinculos.length) {
      const aviso = "Nenhuma turma vinculada. Use Trazer do SIAGE antes de copiar.";
      mostrarFalha(aviso, jsonDaLeitura(leitura, base));
      return;
    }
    const opcoes = vinculos.map((item, indice) => `<option value="${indice}">${escapar(item.turma)} · ${escapar(item.componente || "componente")}</option>`).join("");
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:8px 0;line-height:1.4">Não identifiquei a turma nesta tela. Escolha a turma vinculada.</p><select id="siage-turma-escolha" style="width:100%;padding:8px;border-radius:10px"><option value="">Escolha</option>${opcoes}</select>${botao("Usar esta turma", "siage-turma-ok")}${botaoSecundario("Cancelar", "siage-cancelar-notas")}`);
    caixa.querySelector("#siage-cancelar-notas").onclick = () => painelInicial();
    caixa.querySelector("#siage-turma-ok").onclick = () => {
      const indice = Number(caixa.querySelector("#siage-turma-escolha").value);
      if (!vinculos[indice]) return;
      mostrarResumo(leitura, mesclar(base, vinculos[indice]));
    };
  }

  async function copiar() {
    const periodo = window.SiageLerNotas.periodoDe((document.body?.innerText || "").slice(0, 4000));
    if (periodo.recuperacao_final) {
      mensagem("Recuperação Final fica de fora. Nada foi enviado.", true);
      return;
    }
    if (!periodo.bimester) {
      mensagem("Não achei o período no alto da página. Nada foi enviado.", true);
      return;
    }
    if (filtroPreenchido()) {
      mensagem("A tabela está filtrada. Clique em Limpar e Buscar para copiar a turma toda", true);
      return;
    }
    mensagem("Lendo a tabela…");
    let leitura;
    try {
      leitura = await lerTodas();
    } catch (e) {
      mensagem("Não consegui ler a tabela.", true);
      return;
    }
    if (!leitura.ok) {
      mensagem(leitura.error || "Não consegui ler a tabela.", true);
      return;
    }
    if (!leitura.rows.length) {
      mensagem("Não achei alunos nesta tabela.", true);
      return;
    }
    const base = await contextoDaTela(periodo.bimester);
    const resolvido = await resolverTurma(base);
    if (resolvido.escolher) {
      if (resolvido.erro && !resolvido.vinculos.length) {
        mostrarFalha(resolvido.erro, jsonDaLeitura(leitura, base));
        return;
      }
      pedirTurma(resolvido.vinculos, leitura, base);
      return;
    }
    mostrarResumo(leitura, resolvido.contexto);
  }

  function lupaDoBimestre(numero) {
    const linha = [...document.querySelectorAll("tbody tr")].find((tr) => bimestreDaLinha(tr) === numero);
    if (!linha) return null;
    const rotulo = (el) => norm(`${el.getAttribute("aria-label") || ""} ${el.title || ""} ${el.className || ""}`);
    const botoes = [...linha.querySelectorAll("button, a")];
    return botoes.find((el) => /visualizar|lupa|search|pi-eye|pi-search/.test(rotulo(el)) && !/editar|pencil|lock|salvar|lancar/.test(rotulo(el)))
      || botoes.find((el) => !/editar|pencil|lock|salvar|lancar/.test(rotulo(el)) && (el.innerText || "").trim().length < 3)
      || null;
  }

  function guardarBimestre(numero) {
    chrome.storage.session.set({
      maestroNotasContexto: {
        bimester: numero,
        siage_turma_id: turmaIdDaPagina(),
        componente: campoDaPagina(/componente(?:\s+curricular)?\s*[:\-]\s*([^\n]+)/i),
        turma: campoDaPagina(/turma\s*[:\-]\s*([^\n]+)/i),
        at: Date.now()
      }
    }).catch(() => {});
  }

  let telaAtual = "";

  function painelInicial() {
    telaAtual = "notas";
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:6px 0;color:#707891">A extensão só lê esta tela.</p>${botao("Copiar notas para o Maestro", "siage-copiar-notas")}`);
    caixa.querySelector("#siage-copiar-notas").onclick = () => { copiar().catch(() => mensagem("Não consegui ler a tabela.", true)); };
  }

  function montar() {
    if (!document.body) return;
    if (ehTelaDeNotas()) {
      if (document.getElementById("siage-trazer-notas") && telaAtual === "notas") return;
      painelInicial();
      return;
    }
    if (telaAtual === "notas") document.getElementById("siage-trazer-notas")?.remove();
    telaAtual = "";
    if (!ehListaDeAvaliacoes()) {
      document.getElementById("siage-trazer-notas")?.remove();
      return;
    }
    if (document.getElementById("siage-trazer-notas")) return;
    const escolha = [1, 2, 3, 4].map((numero) => `<button type="button" data-bimestre="${numero}" style="margin:4px 4px 0 0;padding:8px 10px;border:0;border-radius:10px;background:#5b4bdb;color:#fff;font-weight:600;cursor:pointer">${numero}º</button>`).join("");
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:6px 0;color:#707891">Escolha o bimestre. A extensão clica na lupa e para na tabela.</p><div>${escolha}</div>`);
    caixa.querySelectorAll("[data-bimestre]").forEach((item) => {
      item.onclick = () => {
        const numero = Number(item.getAttribute("data-bimestre"));
        const lupa = lupaDoBimestre(numero);
        if (!lupa) {
          mensagem("Não achei a lupa desse bimestre.", true);
          return;
        }
        guardarBimestre(numero);
        lupa.click();
      };
    });
  }

  setInterval(montar, 1500);
  montar();
})();