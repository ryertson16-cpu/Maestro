(() => {
  if (window.__maestroSiageBridge) return;
  window.__maestroSiageBridge = true;
  document.documentElement.dataset.siageExtensao = "pronta";
  document.documentElement.dataset.siageExtensaoVersao = chrome.runtime.getManifest().version;

  function mostrarVersaoInstalada() {
    const versao = document.documentElement.dataset.siageExtensaoVersao;
    if (!versao || !document.body) return;
    const alvos = [];
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) alvos.push(walker.currentNode);
    alvos.forEach((no) => {
      if (/extens[aã]o\s+4\.\d+\.\d+/i.test(no.nodeValue || "")) {
        no.nodeValue = no.nodeValue.replace(/4\.\d+\.\d+/, versao);
      }
    });
  }

  function payload() {
    const el = document.getElementById("maestro-siage-handoff");
    if (!el) return null;
    try { return JSON.parse(el.textContent || "{}"); }
    catch (e) { return null; }
  }

  function enviar(handoff) {
    const senha = String(handoff.senha || "").trim();
    if (senha) {
      try { chrome.storage.session.set({ senha }); } catch (e) {}
    }
    chrome.runtime.sendMessage({ tipo: "abrir-siage", handoff }, (resposta) => {
      if (chrome.runtime.lastError || !resposta || !resposta.ok) {
        document.dispatchEvent(new CustomEvent("maestro-siage-falhou"));
      }
    });
  }

  async function marcarAndamento() {
    const raiz = document.querySelector("[data-siage-roster-start]");
    if (!raiz) return;
    const token = document.querySelector("meta[name='csrf-token']");
    try {
      await fetch(raiz.getAttribute("data-siage-roster-start"), {
        method: "POST",
        headers: {
          Accept: "application/json",
          "X-CSRF-Token": token ? token.content : ""
        },
        credentials: "same-origin"
      });
    } catch (e) {}
  }

  document.addEventListener("click", (event) => {
    const botao = event.target.closest("[data-siage-open]");
    if (!botao) return;
    const handoff = payload();
    if (!handoff) return;
    event.preventDefault();
    marcarAndamento().finally(() => enviar(handoff));
  });

  function enviarAutomatico() {
    const auto = document.querySelector("[data-siage-auto]");
    if (!auto || auto.dataset.enviado === "1") return;
    auto.dataset.enviado = "1";
    const handoff = payload();
    if (handoff) enviar(handoff);
  }

  mostrarVersaoInstalada();
  document.addEventListener("turbo:load", mostrarVersaoInstalada);
  document.addEventListener("turbo:load", enviarAutomatico);
  enviarAutomatico();
})();
