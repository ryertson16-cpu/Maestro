// Permite que o motor (runner.js) leia a senha guardada só na memória (storage.session).
function liberarSessao() {
  chrome.storage.session.setAccessLevel({ accessLevel: "TRUSTED_AND_UNTRUSTED_CONTEXTS" });
}
chrome.runtime.onInstalled.addListener(liberarSessao);
chrome.runtime.onStartup.addListener(liberarSessao);
liberarSessao();

function origensDoMaestro(origin) {
  const lista = [
    origin,
    "http://127.0.0.1:3000",
    "http://localhost:3000",
    "https://cadernomaestro.com.br",
    "https://www.cadernomaestro.com.br"
  ]
    .map((s) => String(s || "").trim().replace(/\/$/, ""))
    .filter((s) => /^https?:\/\//i.test(s));
  return [...new Set(lista)];
}

async function reportarRoster(msg) {
  const corpo = JSON.stringify({
    token: msg.token || "",
    classrooms: msg.classrooms || []
  });
  for (const origem of origensDoMaestro(msg.origin)) {
    try {
      const res = await fetch(`${origem}/siage/extensao/roster`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-Maestro-Token": msg.token || ""
        },
        credentials: "include",
        body: corpo
      });
      if (res.ok) {
        const data = await res.json().catch(() => ({}));
        return { ok: true, review_url: data.review_url, status: data.status };
      }
    } catch (e) {}
  }
  return { ok: false };
}

async function enviarNotasOficiais(msg) {
  const corpo = JSON.stringify({
    token: msg.token || "",
    siage_turma_id: msg.siage_turma_id || "",
    componente: msg.componente || "",
    bimester: msg.bimester,
    rows: msg.rows || [],
    request_id: msg.request_id || null
  });
  let ultimo = "Não consegui falar com o Maestro.";
  for (const origem of origensDoMaestro(msg.origin)) {
    const controle = new AbortController();
    const timer = setTimeout(() => controle.abort(), 20000);
    try {
      const res = await fetch(`${origem}/siage/notas/leituras`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-Maestro-Token": msg.token || ""
        },
        credentials: "include",
        body: corpo,
        signal: controle.signal
      });
      const data = await res.json().catch(() => ({}));
      if (res.ok && data.ok && data.review_url) {
        if (!msg.request_id) await chrome.tabs.create({ url: data.review_url });
        return { ok: true, review_url: data.review_url };
      }
      if (data.error) ultimo = data.error;
      if (res.status === 401 || res.status === 422) return { ok: false, error: data.error || ultimo };
    } catch (e) {
      if (e && e.name === "AbortError") ultimo = "O Maestro não respondeu a tempo.";
    } finally {
      clearTimeout(timer);
    }
  }
  return { ok: false, error: ultimo };
}

async function listarVinculos(msg) {
  let ultimo = "Não consegui falar com o Maestro.";
  for (const origem of origensDoMaestro(msg.origin)) {
    try {
      const res = await fetch(`${origem}/siage/extensao/vinculos`, {
        method: "GET",
        headers: {
          Accept: "application/json",
          "X-Maestro-Token": msg.token || ""
        },
        credentials: "include"
      });
      const data = await res.json().catch(() => ({}));
      if (res.ok && data.ok) return data;
      if (data.error) ultimo = data.error;
      if (res.status === 401) return { ok: false, error: data.error || "unauthorized" };
    } catch (e) {}
  }
  return { ok: false, error: ultimo };
}

async function prepararAbaSiage() {
  const abertas = await chrome.tabs.query({ url: "https://professor.see.pb.gov.br/*" });
  if (abertas.length) return { tab: abertas[0], criada: false };
  const tab = await chrome.tabs.create({ url: "https://professor.see.pb.gov.br/auth", active: false });
  return { tab, criada: true };
}

function pareceLogado(url) {
  const endereco = String(url || "");
  return /^https:\/\/professor\.see\.pb\.gov\.br\//.test(endereco) && !/\/auth\/?($|\?)/.test(endereco);
}

function acordarAba(tabId) {
  chrome.tabs.sendMessage(tabId, { tipo: "iniciar" }, () => void chrome.runtime.lastError);
}

chrome.tabs.onUpdated.addListener((tabId, info, tab) => {
  if (info.status !== "complete" || !tab || !/^https:\/\/professor\.see\.pb\.gov\.br\//.test(tab.url || "")) return;
  chrome.storage.local.get("gradeJob", (data) => {
    const job = data.gradeJob;
    if (!job || [ "concluido", "parado", "failed" ].includes(job.status)) return;
    if (job.tabId && job.tabId !== tabId) return;
    acordarAba(tabId);
  });
});

async function reportarAndamento(msg) {
  const corpo = JSON.stringify({
    token: msg.token || "",
    kind: msg.kind || "grades",
    request_id: msg.request_id,
    stage: msg.stage,
    status: msg.status,
    message: msg.message || "",
    siage_turma_id: msg.siage_turma_id || "",
    page_url: msg.page_url || "",
    page_title: msg.page_title || "",
    detail: msg.detail || "",
    matches: msg.matches || null
  });
  for (const origem of origensDoMaestro(msg.origin)) {
    try {
      const res = await fetch(`${origem}/siage/extensao/andamento`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-Maestro-Token": msg.token || ""
        },
        credentials: "include",
        body: corpo
      });
      if (res.ok) return { ok: true };
      if (res.status === 401) return { ok: false, error: "unauthorized" };
    } catch (e) {}
  }
  return { ok: false };
}

function codigoDaFalha(texto) {
  const t = String(texto || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  if (!t) return "unknown";
  if (/sessao expir|faca login|login expir|nao autentic|unauthorized|sessao encerr/.test(t)) return "session_expired";
  if (/timeout|tempo esgot|passou de \d|demorou demais/.test(t)) return "timeout";
  if (/travad|bloquead|ja esta lancad/.test(t)) return "field_locked";
  if (/turma nao|nao achei a turma|classe nao/.test(t)) return "class_not_found";
  if (/aluno|nao casei|nao achei:/.test(t)) return "student_missing";
  if (/fora do periodo|bimestre fech|data inval|periodo encerr/.test(t)) return "date_out_of_period";
  return "unknown";
}

async function reportarLivro(msg) {
  const falha = msg.status === "failed";
  const codigo = falha ? (msg.failureCode || codigoDaFalha(msg.message)) : "";
  const corpo = JSON.stringify(msg.kind === "grades" ? {
    kind: "grades",
    classroom_id: msg.classroomId,
    bimester: msg.bimester,
    status: msg.status,
    message: msg.message || "",
    failure_code: codigo,
    token: msg.token || ""
  } : {
    lesson_ids: msg.lessonIds || [],
    status: msg.status,
    message: msg.message || "",
    failure_code: codigo,
    token: msg.token || ""
  });
  for (const origem of origensDoMaestro(msg.origin)) {
    try {
      const res = await fetch(`${origem}/siage/extensao/resultado`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-Maestro-Token": msg.token || ""
        },
        credentials: "include",
        body: corpo
      });
      if (res.ok) return { ok: true };
    } catch (e) {}
  }
  return { ok: false };
}

chrome.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg) return;
  if (msg.tipo === "maestro-ledger") {
    reportarLivro(msg).then(sendResponse);
    return true;
  }
  if (msg.tipo === "maestro-roster") {
    reportarRoster(msg).then(sendResponse);
    return true;
  }
  if (msg.tipo === "maestro-notas-oficiais") {
    enviarNotasOficiais(msg).then(sendResponse);
    return true;
  }
  if (msg.tipo === "maestro-vinculos") {
    listarVinculos(msg).then(sendResponse);
    return true;
  }
  if (msg.tipo === "maestro-busca-progresso") {
    reportarAndamento(msg).then(sendResponse);
    return true;
  }
  if (msg.tipo === "abrir-siage") {
    const handoff = msg.handoff || {};
    const senha = String(handoff.senha || "").trim();
    const modo = handoff.mode || (handoff.job && handoff.job.kind) || "";
    const maestroTabId = sender && sender.tab && sender.tab.id;
    (async () => {
      try {
        if (senha) await chrome.storage.session.set({ senha });
      } catch (e) {}
      const jobBase = Object.assign({}, handoff.job || {}, { maestroTabId });
      handoff.job = jobBase;
      if (modo === "grade_fetch") {
        await chrome.storage.local.set({ gradeHandoff: handoff, gradeJob: jobBase });
      } else if (modo === "roster") {
        await chrome.storage.local.set({ rosterHandoff: handoff, rosterJob: jobBase });
      } else {
        await chrome.storage.local.set({ handoff, job: jobBase });
        await chrome.storage.local.remove(["rosterHandoff", "rosterJob"]);
      }
      const aba = await prepararAbaSiage();
      const job = Object.assign({}, jobBase, { tabId: aba.tab.id, abertaPelaExtensao: aba.criada });
      handoff.job = job;
      const logado = !aba.criada && pareceLogado(aba.tab.url);
      if (modo === "grade_fetch") {
        await chrome.storage.local.set({ gradeHandoff: handoff, gradeJob: job });
        if (logado) {
          await chrome.tabs.update(aba.tab.id, { active: false });
          acordarAba(aba.tab.id);
        } else {
          await chrome.tabs.update(aba.tab.id, { url: "https://professor.see.pb.gov.br/auth", active: true });
        }
      } else if (modo === "roster") {
        await chrome.storage.local.set({ rosterHandoff: handoff, rosterJob: job });
        if (!aba.criada) await chrome.tabs.update(aba.tab.id, { url: "https://professor.see.pb.gov.br/diario/minhas-turmas/listagem-turmas", active: false });
      } else if (!aba.criada) {
        await chrome.storage.local.set({ handoff, job });
        await chrome.tabs.update(aba.tab.id, { url: "https://professor.see.pb.gov.br/diario/minhas-turmas/listagem-turmas", active: false });
      }
      sendResponse({ ok: true, tabId: aba.tab.id });
    })().catch((erro) => sendResponse({ ok: false, erro: String(erro && erro.message || erro) }));
    return true;
  }
  if (msg.tipo === "focar-aba-siage") {
    const id = msg.tabId || (sender && sender.tab && sender.tab.id);
    if (id) chrome.tabs.update(id, { active: true });
    sendResponse({ ok: true });
    return true;
  }
  if (msg.tipo === "devolver-foco") {
    if (msg.maestroTabId) chrome.tabs.update(msg.maestroTabId, { active: true });
    sendResponse({ ok: true });
    return true;
  }
  if (msg.tipo === "fechar-aba-siage") {
    if (msg.tabId && msg.abertaPelaExtensao) chrome.tabs.remove(msg.tabId);
    sendResponse({ ok: true });
    return true;
  }
});
