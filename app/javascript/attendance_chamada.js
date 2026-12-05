const DB_NAME = "maestro-chamada"
const STORE = "pending"

function openDb() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1)
    request.onupgradeneeded = () => {
      const db = request.result
      if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: "clientKey" })
    }
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
}

function putPending(record) {
  return openDb().then((db) => new Promise((resolve, reject) => {
    const tx = db.transaction(STORE, "readwrite")
    tx.objectStore(STORE).put(record)
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(tx.error)
  }))
}

function allPending() {
  return openDb().then((db) => new Promise((resolve, reject) => {
    const tx = db.transaction(STORE, "readonly")
    const request = tx.objectStore(STORE).getAll()
    request.onsuccess = () => resolve(request.result || [])
    request.onerror = () => reject(request.error)
  }))
}

function deletePending(clientKey) {
  return openDb().then((db) => new Promise((resolve, reject) => {
    const tx = db.transaction(STORE, "readwrite")
    tx.objectStore(STORE).delete(clientKey)
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(tx.error)
  }))
}

function csrfToken() {
  return document.querySelector('meta[name="csrf-token"]')?.content || ""
}

function paint(button, status) {
  button.dataset.status = status
  button.classList.remove("is-present", "is-absent", "is-late", "is-justified")
  button.classList.add("is-" + status)
}

function updateCount(root) {
  const absent = root.querySelectorAll("[data-call-student][data-status='absent']").length
  const late = root.querySelectorAll("[data-call-student][data-status='late']").length
  const justified = root.querySelectorAll("[data-call-student][data-status='justified']").length
  const target = root.querySelector("[data-call-count]")
  if (target) target.textContent = `${absent} falta(s) · ${late} atraso(s) · ${justified} justificada(s)`
}

function payloadFor(root) {
  const entries = Array.from(root.querySelectorAll("[data-call-student]")).map((button) => ({
    enrollment_id: button.dataset.enrollmentId,
    status: button.dataset.status || "present"
  }))
  return {
    classroom_id: root.dataset.classroomId,
    attendance_date: root.dataset.attendanceDate,
    time_slot: root.dataset.timeSlot,
    client_key: root.dataset.clientKey,
    entries
  }
}

async function sendPayload(url, body) {
  const response = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      "X-CSRF-Token": csrfToken()
    },
    body: JSON.stringify(body)
  })
  if (!response.ok) throw new Error("sync")
}

async function remember(root) {
  const body = payloadFor(root)
  await putPending({
    clientKey: root.dataset.clientKey,
    url: root.dataset.syncUrl,
    body
  })
  if (!navigator.onLine) return
  try {
    await sendPayload(root.dataset.syncUrl, body)
    await deletePending(root.dataset.clientKey)
  } catch (_error) {
    // fica no IndexedDB até a rede voltar
  }
}

async function flushPending() {
  if (!navigator.onLine) return
  const rows = await allPending()
  for (const row of rows) {
    try {
      await sendPayload(row.url, row.body)
      await deletePending(row.clientKey)
    } catch (_error) {
      // tenta de novo no próximo online
    }
  }
}

function bindCall(root) {
  if (root.dataset.callBound === "true") return
  root.dataset.callBound = "true"
  const choice = root.querySelector("[data-call-choice]")
  const choiceName = root.querySelector("[data-call-choice-name]")
  let held = null
  let timer = null
  let openedByHold = false

  const closeChoice = () => {
    held = null
    if (choice) choice.hidden = true
  }

  root.querySelectorAll("[data-call-student]").forEach((button) => {
    button.addEventListener("contextmenu", (event) => event.preventDefault())
    button.addEventListener("pointerdown", () => {
      timer = window.setTimeout(() => {
        openedByHold = true
        held = button
        if (choiceName) choiceName.textContent = button.textContent.trim()
        if (choice) choice.hidden = false
      }, 550)
    })
    button.addEventListener("pointerup", () => {
      window.clearTimeout(timer)
    })
    button.addEventListener("pointerleave", () => {
      window.clearTimeout(timer)
    })
    button.addEventListener("click", () => {
      if (openedByHold) {
        openedByHold = false
        return
      }
      if (choice && !choice.hidden) return
      const next = button.dataset.status === "absent" ? "present" : "absent"
      paint(button, next)
      updateCount(root)
      remember(root)
    })
  })

  root.querySelectorAll("[data-call-choice-status]").forEach((button) => {
    button.addEventListener("click", () => {
      if (!held) return
      paint(held, button.dataset.callChoiceStatus)
      updateCount(root)
      remember(root)
      closeChoice()
    })
  })

  root.querySelector("[data-call-choice-close]")?.addEventListener("click", closeChoice)
  updateCount(root)
}

function boot() {
  document.querySelectorAll("[data-chamada]").forEach((root) => bindCall(root))
  flushPending()
}

document.addEventListener("turbo:load", boot)
window.addEventListener("online", flushPending)
if (document.readyState !== "loading") boot()
