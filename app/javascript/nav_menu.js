function panelFor(details) {
  return details.querySelector("[data-nav-panel]") || details._panel || null
}

function floatPanel(details) {
  const caret = details.querySelector("[data-nav-caret]")
  const panel = panelFor(details)
  if (!caret || !panel) return

  details._panel = panel
  panel.classList.add("is-floating")
  document.body.appendChild(panel)

  const rect = caret.getBoundingClientRect()
  const width = panel.offsetWidth
  let left = rect.left
  if (left + width > window.innerWidth - 8) left = Math.max(8, window.innerWidth - width - 8)
  panel.style.top = `${rect.bottom + 8}px`
  panel.style.left = `${left}px`
}

function dockPanel(details) {
  const panel = details._panel
  if (!panel || !details.isConnected) return
  panel.classList.remove("is-floating")
  panel.style.top = ""
  panel.style.left = ""
  details.appendChild(panel)
}

function closeAll(except) {
  document.querySelectorAll("[data-nav-item] details").forEach((details) => {
    if (details === except) return
    details.open = false
  })
}

document.addEventListener("toggle", (event) => {
  const details = event.target
  if (!(details instanceof HTMLDetailsElement)) return
  if (!details.closest("[data-nav-item]") && !details._panel) return
  if (details.open) floatPanel(details)
  else dockPanel(details)
}, true)

document.addEventListener("click", (event) => {
  const burger = event.target.closest("[data-nav-burger]")
  if (!burger) return
  const nav = document.querySelector("[data-main-nav]")
  if (!nav) return
  const open = nav.classList.toggle("is-open")
  burger.setAttribute("aria-expanded", open ? "true" : "false")
})

document.addEventListener("click", (event) => {
  const caret = event.target.closest("[data-nav-caret]")
  if (caret) {
    event.preventDefault()
    const details = caret.closest("details")
    const willOpen = !details.open
    closeAll(details)
    details.open = willOpen
    return
  }

  if (event.target.closest(".nav-panel")) return
  if (!event.target.closest("[data-nav-item]")) closeAll()
})

window.addEventListener("resize", () => {
  document.querySelectorAll("[data-nav-item] details[open]").forEach(floatPanel)
})

document.addEventListener("scroll", (event) => {
  if (event.target === document || event.target === document.documentElement) return
  document.querySelectorAll("[data-nav-item] details[open]").forEach((details) => {
    if (event.target.contains(details)) floatPanel(details)
  })
}, true)

document.addEventListener("keydown", (event) => {
  if (event.key !== "Escape") return
  closeAll()
  document.querySelectorAll(".actions-more[open], .header-account[open]").forEach((details) => {
    details.open = false
  })
})

document.addEventListener("click", (event) => {
  document.querySelectorAll(".actions-more[open], .header-account[open]").forEach((details) => {
    if (!details.contains(event.target)) details.open = false
  })
})

document.addEventListener("scroll", () => {
  document.querySelectorAll(".actions-more[open]").forEach((details) => {
    details.open = false
  })
}, true)

document.addEventListener("turbo:before-cache", () => {
  document.querySelectorAll("[data-nav-item] details").forEach((details) => {
    details.open = false
    dockPanel(details)
  })
})

document.addEventListener("turbo:load", () => closeAll())
