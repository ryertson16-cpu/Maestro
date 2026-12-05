const STATUS_LABEL = {
  delivered: "Entregue",
  delivered_late: "Entregue com atraso",
  in_progress: "Em andamento",
  not_delivered: "Não entregou",
  missed_exam: "Aluno faltou a prova",
  waived: "Dispensada"
}

function foldName(text) {
  return text.toString().normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
}

function gradeForm() {
  return document.querySelector("[data-offline-grades-form]")
}

function markDirty() {
  window.maestroGradesDirty = true
  document.querySelectorAll("[data-grades-dirty]").forEach((node) => {
    node.hidden = false
  })
}

function clearDirty() {
  window.maestroGradesDirty = false
  document.querySelectorAll("[data-grades-dirty]").forEach((node) => {
    node.hidden = true
  })
}

function formatScore(raw) {
  const number = Number(raw)
  if (!Number.isFinite(number)) return "—"
  return number.toFixed(1).replace(".", ",")
}

function paintStatus(row) {
  const button = row.querySelector("[data-status-toggle]")
  const date = row.querySelector("[data-submitted-on]")
  const decision = row.querySelector("[data-delivery-decision]")
  if (!button || !date) return

  const submitted = date.value || ""
  const choice = decision?.value || ""
  const due = button.dataset.due || ""
  const today = button.dataset.today || ""
  let status = "in_progress"
  if (choice === "waived") status = "waived"
  else if (submitted && submitted <= due) status = "delivered"
  else if (submitted && submitted > due) status = "delivered_late"
  else if (today > due) status = "not_delivered"

  button.className = `activity-status-tag status-${status}`
  button.textContent = STATUS_LABEL[status] || status
  row.dataset.gradeStatus = status
}

function activeFilter() {
  return document.querySelector("[data-grade-filter].is-on")?.dataset.gradeFilter || "todos"
}

function rowMatches(row) {
  const query = foldName(document.querySelector("[data-grade-search]")?.value || "")
  const name = foldName(row.dataset.gradeName || "")
  if (query && !name.includes(query)) return false

  const status = row.dataset.gradeStatus
  const score = row.querySelector("[data-score-input]")?.value?.trim()
  const blank = !score
  const filter = activeFilter()
  if (filter === "entregues") return status === "delivered"
  if (filter === "atraso") return status === "delivered_late"
  if (filter === "nao") return status === "not_delivered"
  if (filter === "sem-nota") return blank
  return true
}

function applyGradeFilters() {
  document.querySelectorAll("[data-grade-row]").forEach((row) => {
    row.hidden = !rowMatches(row)
  })
}

function commitScore(cell, save) {
  const input = cell.querySelector("[data-score-input]")
  const display = cell.querySelector("[data-score-open]")
  if (!input || !display) return
  const max = Number(cell.dataset.max || 10)

  if (save) {
    const raw = input.value.trim().replace(",", ".")
    if (raw === "") {
      input.value = ""
      display.textContent = "—"
    } else {
      const number = Number(raw)
      if (!Number.isFinite(number) || number < 0 || number > max) {
        const limit = max.toFixed(1).replace(".", ",")
        window.MaestroToast?.show({ kind: "error", message: `A nota fica entre 0 e ${limit}.` })
        input.focus()
        return
      }
      input.value = number.toFixed(1)
      display.textContent = formatScore(number)
      markDirty()
    }
  } else {
    input.value = input.dataset.original || ""
  }

  const row = cell.closest("tr")
  if (row) row.dataset.gradeBlank = input.value.trim() ? "0" : "1"
  input.classList.add("visually-hidden")
  display.hidden = false
  applyGradeFilters()
}

document.addEventListener("click", (event) => {
  const bulk = event.target.closest("[data-bulk-cleanup]")
  if (bulk?.form) {
    const select = bulk.form.querySelector("[name='cleanup_action']")
    if (select) select.value = bulk.dataset.bulkCleanup
  }

  const open = event.target.closest("[data-score-open]")
  if (open) {
    const cell = open.closest("[data-score-cell]")
    const input = cell?.querySelector("[data-score-input]")
    if (!input) return
    input.dataset.original = input.value
    input.classList.remove("visually-hidden")
    open.hidden = true
    input.focus()
    input.select()
    return
  }

  const toggle = event.target.closest("[data-status-toggle]")
  if (toggle) {
    const row = toggle.closest("tr")
    const date = row?.querySelector("[data-submitted-on]")
    const decision = row?.querySelector("[data-delivery-decision]")
    if (!row || !date || !decision) return
    const status = row.dataset.gradeStatus
    if (status === "delivered" || status === "delivered_late") {
      date.value = ""
      decision.value = "not_delivered"
    } else {
      date.value = toggle.dataset.today || ""
      decision.value = ""
    }
    paintStatus(row)
    markDirty()
    applyGradeFilters()
  }

  if (event.target.closest("[data-fill-today]")) {
    const row = event.target.closest("tr")
    if (row) window.setTimeout(() => paintStatus(row), 0)
  }
})

document.addEventListener("keydown", (event) => {
  const input = event.target.closest("[data-score-input]")
  if (!input) return
  if (event.key !== "Enter" && event.key !== "Escape") return
  event.preventDefault()
  commitScore(input.closest("[data-score-cell]"), event.key === "Enter")
})

document.addEventListener("input", (event) => {
  if (event.target.matches("[data-grade-search]")) {
    applyGradeFilters()
    return
  }
  if (event.target.closest("[data-offline-grades-form]")) markDirty()
})

document.addEventListener("click", (event) => {
  const chip = event.target.closest("[data-grade-filter]")
  if (!chip) return
  chip.parentElement?.querySelectorAll("[data-grade-filter]").forEach((item) => {
    item.classList.toggle("is-on", item === chip)
  })
  applyGradeFilters()
})

document.addEventListener("submit", (event) => {
  if (event.target.matches("[data-offline-grades-form]")) clearDirty()
})

window.addEventListener("beforeunload", (event) => {
  if (!window.maestroGradesDirty) return
  event.preventDefault()
  event.returnValue = ""
})

document.addEventListener("turbo:before-visit", (event) => {
  if (!window.maestroGradesDirty) return
  if (window.confirm("Há notas não salvas. Sair mesmo assim?")) {
    clearDirty()
    return
  }
  event.preventDefault()
})

document.addEventListener("turbo:load", applyGradeFilters)
document.addEventListener("DOMContentLoaded", applyGradeFilters)
