function guardSiageExtension() {
  document.addEventListener("click", (event) => {
    const botao = event.target.closest("[data-siage-open]")
    if (!botao) return
    if (document.documentElement.dataset.siageExtensao === "pronta") return
    event.preventDefault()
    event.stopPropagation()
    document.querySelector("[data-siage-extension-missing]")?.removeAttribute("hidden")
  }, true)

  document.addEventListener("maestro-siage-falhou", () => {
    document.querySelector("[data-siage-extension-missing]")?.removeAttribute("hidden")
  })
}

function startSiageRosterPoll() {
  const root = document.querySelector("[data-siage-roster-poll]")
  if (!root) return

  const url = root.getAttribute("data-siage-roster-poll")
  const wait = document.querySelector("[data-siage-roster-wait]")
  if (!url) return

  document.addEventListener("click", (event) => {
    if (event.target.closest("[data-siage-open]")) wait?.removeAttribute("hidden")
  })

  window.setInterval(async () => {
    try {
      const response = await fetch(url, {
        headers: { Accept: "application/json" },
        credentials: "same-origin"
      })
      if (!response.ok) return
      const data = await response.json()
      if (data.message && wait) wait.textContent = data.message
      if (data.failed && wait) {
        wait.removeAttribute("hidden")
        return
      }
      if (data.ready) window.location.reload()
    } catch (_error) {}
  }, 2000)
}

document.addEventListener("turbo:load", startSiageRosterPoll)
document.addEventListener("turbo:load", startSiageFetchPoll)
guardSiageExtension()
startSiageRosterPoll()
startSiageFetchPoll()

function startSiageFetchPoll() {
  const root = document.querySelector("[data-siage-fetch-poll]")
  if (!root || root.dataset.observando === "1") return
  root.dataset.observando = "1"
  const url = root.getAttribute("data-siage-fetch-poll")
  const message = root.querySelector("[data-siage-fetch-message]")
  window.setInterval(async () => {
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return
      const data = await response.json()
      if (data.message && message) message.textContent = data.message
      if (data.ready) window.location.assign(data.review_url || window.location.pathname)
      if (data.failed || data.needs_user || data.awaiting_link) window.location.reload()
    } catch (_error) {}
  }, 2000)
}
