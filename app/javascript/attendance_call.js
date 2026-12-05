function rowStatus(row) {
  const late = row.querySelector("[data-attendance-late]")
  const justified = row.querySelector("[data-attendance-justified]")
  const sw = row.querySelector("[data-attendance-switch]")

  if (justified && justified.checked) return "justified"
  if (late && late.checked) return "late"
  return sw && sw.checked ? "present" : "absent"
}

function paintRow(row, status) {
  const cell = row.querySelector(".attendance-status-cell")
  const sw = row.querySelector("[data-attendance-switch]")
  const late = row.querySelector("[data-attendance-late]")
  const justified = row.querySelector("[data-attendance-justified]")

  if (late) late.checked = status === "late"
  if (justified) justified.checked = status === "justified"
  if (sw) sw.checked = status !== "absent"
  if (cell) {
    cell.classList.remove("status-present", "status-absent", "status-justified", "status-late")
    cell.classList.add("status-" + status)
  }
  row.classList.toggle("is-absent", status === "absent")
}

function updateSummaryIn(root) {
  const counts = { total: 0, present: 0, absent: 0, justified: 0, late: 0 }

  root.querySelectorAll("[data-attendance-row]").forEach((row) => {
    counts.total += 1
    const status = rowStatus(row)
    if (Object.prototype.hasOwnProperty.call(counts, status)) counts[status] += 1
  })

  root.querySelectorAll("[data-summary-count]").forEach((el) => {
    const key = el.getAttribute("data-summary-count")
    if (Object.prototype.hasOwnProperty.call(counts, key)) el.textContent = String(counts[key])
  })
}

function updateSummary() {
  const blocks = document.querySelectorAll("[data-attendance-block]")
  if (blocks.length) {
    blocks.forEach((block) => updateSummaryIn(block))
    return
  }
  updateSummaryIn(document)
}

function applyChoice(row, target) {
  const sw = row.querySelector("[data-attendance-switch]")
  const late = row.querySelector("[data-attendance-late]")
  const justified = row.querySelector("[data-attendance-justified]")

  if (target === sw && sw && !sw.checked) {
    if (late) late.checked = false
    if (justified) justified.checked = false
  }
  if (target === late && late && late.checked) {
    if (justified) justified.checked = false
    if (sw) sw.checked = true
  }
  if (target === justified && justified && justified.checked) {
    if (late) late.checked = false
    if (sw) sw.checked = true
  }

  paintRow(row, rowStatus(row))
  updateSummaryIn(row.closest("[data-attendance-block]") || document)
}

function onAttendanceChange(event) {
  const target = event.target
  if (!target || !target.closest) return
  const row = target.closest("[data-attendance-row]")
  if (!row) return
  applyChoice(row, target)
}

document.addEventListener("click", (event) => {
  const source = event.target
  if (!source || !source.closest) return
  const marcarTodos = source.closest("[data-attendance-mark-all]")
  if (!marcarTodos) return

  event.preventDefault()
  const root = marcarTodos.closest("[data-attendance-block]") || document
  const rows = Array.from(root.querySelectorAll("[data-attendance-row]:not(.is-inactive)"))
  const undoes = rows.some((row) => rowStatus(row) !== "present")
  if (undoes && !window.confirm("Há faltas, atrasos ou justificativas neste tempo. Marcar todos como presentes apaga essas marcas.")) return
  rows.forEach((row) => {
    paintRow(row, "present")
    row.dispatchEvent(new Event("change", { bubbles: true }))
  })
  updateSummaryIn(root)
  document.dispatchEvent(new CustomEvent("attendance:changed"))
})

document.addEventListener("change", onAttendanceChange)
document.addEventListener("input", onAttendanceChange)
document.addEventListener("turbo:load", updateSummary)
document.addEventListener("turbo:render", updateSummary)
document.addEventListener("DOMContentLoaded", updateSummary)
updateSummary()

function foldAttendanceName(value) {
  return (value || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
}

function applyAttendanceFilters(block) {
  const query = foldAttendanceName(block.querySelector("[data-attendance-search]")?.value)
  const pressed = block.querySelector("[data-attendance-filter][aria-pressed='true']")
  const filter = pressed?.getAttribute("data-attendance-filter") || "all"
  const counts = { all: 0, present: 0, absent: 0, justified: 0, late: 0 }

  block.querySelectorAll("[data-attendance-row]:not(.is-inactive)").forEach((row) => {
    const status = rowStatus(row)
    counts.all += 1
    if (Object.prototype.hasOwnProperty.call(counts, status)) counts[status] += 1
    const notes = row.querySelector(".attendance-notes-input")?.value?.trim() || ""
    const changed = status !== "present" || notes.length > 0
    const name = foldAttendanceName(row.getAttribute("data-attendance-name"))
    const matchesQuery = query.length === 0 || name.includes(query)
    const matchesFilter = filter === "all" || (filter === "changed" ? changed : status === filter)
    row.hidden = !(matchesQuery && matchesFilter)
    row.querySelector(".attendance-notes-input")?.classList.toggle("is-filled", notes.length > 0)
  })

  block.querySelectorAll("[data-filter-count]").forEach((el) => {
    const key = el.getAttribute("data-filter-count")
    if (Object.prototype.hasOwnProperty.call(counts, key)) el.textContent = counts[key]
  })
}

document.addEventListener("input", (event) => {
  const block = event.target.closest?.("[data-attendance-block]")
  if (!block) return
  if (event.target.matches("[data-attendance-search], .attendance-notes-input")) applyAttendanceFilters(block)
})

document.addEventListener("click", (event) => {
  const button = event.target.closest?.("[data-attendance-filter]")
  if (button) {
    const block = button.closest("[data-attendance-block]")
    block.querySelectorAll("[data-attendance-filter]").forEach((item) => {
      item.setAttribute("aria-pressed", item === button ? "true" : "false")
    })
    applyAttendanceFilters(block)
    return
  }

  const name = event.target.closest?.("[data-attendance-name-toggle]")
  if (!name || name.disabled) return
  const row = name.closest("[data-attendance-row]")
  const sw = row?.querySelector("[data-attendance-switch]")
  if (!sw || sw.disabled) return
  sw.checked = !sw.checked
  sw.dispatchEvent(new Event("change", { bubbles: true }))
})

document.addEventListener("attendance:changed", () => {
  document.querySelectorAll("[data-attendance-block]").forEach(applyAttendanceFilters)
  document.querySelectorAll("[data-attendance-dirty]").forEach((el) => {
    el.hidden = false
  })
  window.maestroAttendanceDirty = true
})

document.addEventListener("turbo:load", () => {
  document.querySelectorAll("[data-attendance-block]").forEach(applyAttendanceFilters)
})

window.addEventListener("beforeunload", (event) => {
  if (!window.maestroAttendanceDirty) return
  event.preventDefault()
  event.returnValue = ""
})

document.addEventListener("turbo:before-visit", (event) => {
  if (!window.maestroAttendanceDirty) return
  if (!window.confirm("Há alterações de chamada sem salvar. Sair mesmo assim?")) event.preventDefault()
})

document.addEventListener("submit", (event) => {
  if (event.target.querySelector?.("[data-attendance-savebar]")) window.maestroAttendanceDirty = false
})