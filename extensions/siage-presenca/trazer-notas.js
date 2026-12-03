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

  async function contextoValido() {
    let guardado = null;
    try { guardado = (await chrome.storage.session.get("maestroNotasContexto")).maestroNotasContexto; } catch (e) {}
    const turma = turmaIdDaPagina();
    const fresco = guardado && Date.now() - Number(guardado.at || 0) <= ESPERA_BIMESTRE;
    const mesmaTurma = guardado && (!turma || !guardado.siage_turma_id || guardado.siage_turma_id === turma);
    if (fresco && mesmaTurma && guardado.bimester >= 1 && guardado.bimester <= 4) return guardado;
    return null;
  }

  function pedirBimestre() {
    return new Promise((resolve) => {
      const caixa = desenhar(`<b>Qual é o bimestre desta tela?</b>
        <p style="margin:6px 0;color:#707891">A extensão não viu o período na página Avaliações.</p>
        <select id="siage-bimestre-escolha" style="width:100%;padding:8px;border-radius:10px">
          <option value="">Escolha</option>
          <option value="1">1º bimestre</option>
          <option value="2">2º bimestre</option>
          <option value="3">3º bimestre</option>
          <option value="4">4º bimestre</option>
        </select>
        ${botao("Usar este bimestre", "siage-bimestre-ok")}`);
      caixa.querySelector("#siage-bimestre-ok").onclick = () => {
        const valor = Number(caixa.querySelector("#siage-bimestre-escolha").value);
        if (valor >= 1 && valor <= 4) resolve(valor);
      };
    });
  }

  async function credenciais() {
    const local = await chrome.storage.local.get(["handoff", "rosterHandoff"]);
    const origem = local.handoff || local.rosterHandoff || {};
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

  async function trazer() {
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
    let contexto = await contextoValido();
    if (!contexto) {
      const escolhido = await pedirBimestre();
      contexto = {
        bimester: escolhido,
        siage_turma_id: turmaIdDaPagina(),
        componente: campoDaPagina(/componente(?:\s+curricular)?\s*[:\-]\s*([^\n]+)/i),
        turma: campoDaPagina(/turma\s*[:\-]\s*([^\n]+)/i)
      };
    }
    const resumo = `${contexto.bimester}º bimestre · ${contexto.componente || "componente"} · ${contexto.turma || "turma"} · ${leitura.rows.length} alunos lidos`;
    const extra = leitura.aviso ? `<p style="color:#9f1239">${leitura.aviso}</p>` : "";
    const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:8px 0;line-height:1.4">${resumo}</p>${extra}${botao("Enviar para o Maestro", "siage-enviar-notas")}`);
    caixa.querySelector("#siage-enviar-notas").onclick = async () => {
      mensagem("Enviando…");
      const resposta = await enviar(leitura, contexto);
      if (!resposta || !resposta.ok) {
        mensagem(resposta && resposta.error ? resposta.error : "Não consegui enviar as notas.", true);
        return;
      }
      mensagem("Abri a conferência no Maestro. Nada foi gravado ainda.");
    };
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

  function montar() {
    if (!document.body) return;
    if (ehTelaDeNotas()) {
      if (document.getElementById("siage-trazer-notas")) return;
      const caixa = desenhar(`<b>Notas oficiais</b> <span style="color:#707891">${versao()}</span><p style="margin:6px 0;color:#707891">A extensão só lê esta tela.</p>${botao("Trazer notas para o Maestro", "siage-trazer-notas-botao")}`);
      caixa.querySelector("#siage-trazer-notas-botao").onclick = () => { trazer().catch(() => mensagem("Não consegui ler a tabela.", true)); };
      return;
    }
    if (!ehListaDeAvaliacoes() || document.getElementById("siage-trazer-notas")) return;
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