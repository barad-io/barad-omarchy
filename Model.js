.pragma library

var HARNESS_LABELS = {
  claude: "Claude",
  codex: "Codex",
  grok: "Grok",
  agy: "Antigravity",
  antigravity: "Antigravity",
  copilot: "Copilot",
  opencode: "OpenCode",
  muse: "Muse"
}

function canonicalHarnessId(session) {
  var id = String((session && (session.agent || session.provider)) || "").toLowerCase()
  if (id === "antigravity") return "agy"
  if (HARNESS_LABELS[id]) return id
  return ""
}

function harnessLabel(session) {
  var id = canonicalHarnessId(session)
  if (id && HARNESS_LABELS[id]) return HARNESS_LABELS[id]
  var raw = String((session && (session.agent || session.provider)) || "").toLowerCase()
  if (!raw) return "Agent"
  return raw.charAt(0).toUpperCase() + raw.slice(1)
}

function shortModel(model) {
  var s = String(model || "").trim()
  if (!s || s === "default") return ""
  return s
}

function isArchived(session) {
  if (!session) return true
  if (session.machine_status === "archived" || session.machine_status === "deleting") return true
  var a = String(session.archived_at || "")
  return a !== "" && a.indexOf("0001-01-01") !== 0
}

function isAuthRequired(session) {
  if (!session) return false
  return Number(session.runtime_version || 0) >= 2 && session.agent_authenticated === false
}

function deriveState(session) {
  if (!session) return "asleep"
  var ms = String(session.machine_status || "dehydrated")
  if (ms === "broken") return "error"
  if (session.current_turn_id || (ms === "hydrated" && Number(session.active_background_tasks || 0) > 0)) {
    return "running"
  }
  if (isAuthRequired(session)) return "sign-in"
  if (ms === "hydrating") return "waking"
  if (session.pending_turn) {
    if (ms === "dehydrated") return "asleep"
    if (ms === "dehydrating") return "waking"
    return "running"
  }
  if (String(session.latest_terminal_turn_id || "") !== "" && String(session.latest_terminal_turn_status || "") === "failed") {
    return "error"
  }
  if (ms === "dehydrating") return "saving"
  if (ms === "hydrated") return "idle"
  return "asleep"
}

function toBool(v, fallback) {
  if (typeof v === "boolean") return v
  if (typeof v === "string") return v.toLowerCase() === "true" || v === "1"
  return fallback
}

function stateRank(state) {
  switch (state) {
  case "sign-in": return 0
  case "error": return 1
  case "running": return 2
  case "waking": return 3
  case "idle": return 4
  case "saving": return 5
  default: return 6
  }
}

function sessionGroup(state, unread) {
  if (state === "sign-in" || state === "error" || unread) return "needs-you"
  if (state === "running" || state === "waking") return "running"
  return "resting"
}

function groupRank(group) {
  if (group === "needs-you") return 0
  if (group === "running") return 1
  return 2
}

function groupLabel(group) {
  if (group === "needs-you") return "NEEDS YOU"
  if (group === "running") return "RUNNING"
  return "RESTING"
}

function parseTimestampMs(iso) {
  var s = String(iso || "")
  if (!s || s.indexOf("0001-01-01") === 0) return 0
  var t = Date.parse(s)
  return isFinite(t) ? t : 0
}

function formatRelativeTime(iso, nowMs) {
  var ts = parseTimestampMs(iso)
  if (ts <= 0) return ""
  var ref = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now()
  var sec = Math.max(0, Math.floor((ref - ts) / 1000))
  if (sec < 60) return "now"
  var min = Math.floor(sec / 60)
  if (min < 60) return min + "m"
  var hr = Math.floor(min / 60)
  if (hr < 24) return hr + "h"
  var day = Math.floor(hr / 24)
  if (day < 30) return day + "d"
  return Math.floor(day / 30) + "mo"
}

function formatCredits(balanceUsdNanos) {
  var n = Number(balanceUsdNanos)
  if (!isFinite(n)) return ""
  var neg = n < 0
  var abs = Math.abs(n) / 1e9
  return (neg ? "-$" : "$") + abs.toFixed(2)
}

function parseReviewedPrefs(raw) {
  if (!raw || !String(raw).trim()) return null
  try {
    var obj = JSON.parse(String(raw))
    if (!obj || typeof obj !== "object" || !obj.reviewed || typeof obj.reviewed !== "object" || Array.isArray(obj.reviewed)) {
      return null
    }
    return obj.reviewed
  } catch (e) {
    return null
  }
}

function isSessionUnread(session, reviewedMap) {
  if (!session || !reviewedMap || typeof reviewedMap !== "object") return false
  if (session.state === "running" || session.state === "waking" || session.state === "error" || session.state === "sign-in") return false
  var latest = String(session.latestTurnId || "")
  if (!latest) return false
  return latest !== String(reviewedMap[session.id] || "")
}

function applyReviewed(sessions, reviewedMap) {
  if (!Array.isArray(sessions)) return []
  var out = []
  for (var i = 0; i < sessions.length; i++) {
    var s = sessions[i]
    var unread = isSessionUnread(s, reviewedMap)
    var grp = sessionGroup(s.state, unread)
    out.push(Object.assign({}, s, {
      unread: unread,
      group: grp,
      groupLabel: groupLabel(grp)
    }))
  }
  out.sort(function(a, b) {
    var ga = groupRank(a.group)
    var gb = groupRank(b.group)
    if (ga !== gb) return ga - gb
    var ra = stateRank(a.state)
    var rb = stateRank(b.state)
    if (ra !== rb) return ra - rb
    if (a.updatedMs !== b.updatedMs) return b.updatedMs - a.updatedMs
    return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)
  })
  return out
}

function parseSessionsPayload(raw, reviewedMap) {
  if (!raw || !String(raw).trim()) return { ok: false, error: "empty output" }
  var parsed
  try {
    parsed = JSON.parse(String(raw))
  } catch (e) {
    return { ok: false, error: "invalid JSON" }
  }

  var rawSessions = []
  var rawProjects = []
  if (Array.isArray(parsed)) {
    rawSessions = parsed
  } else if (parsed && typeof parsed === "object") {
    rawSessions = Array.isArray(parsed.sessions) ? parsed.sessions : []
    rawProjects = Array.isArray(parsed.projects) ? parsed.projects : []
  } else {
    return { ok: false, error: "unexpected payload" }
  }

  var projectNames = {}
  for (var p = 0; p < rawProjects.length; p++) {
    var proj = rawProjects[p]
    if (proj && proj.project_id && proj.name && proj.project_id !== "default") {
      projectNames[proj.project_id] = String(proj.name)
    }
  }

  var out = []
  for (var i = 0; i < rawSessions.length; i++) {
    var s = rawSessions[i]
    if (!s || !s.session_id || isArchived(s)) continue
    var state = deriveState(s)
    var pid = String(s.project_id || "default")
    var projectName = projectNames[pid] || ""
    var title = String(s.name || "").trim()
    if (!title) title = String(s.session_id)
    var updatedAt = s.updated_at || s.created_at || ""
    var updatedMs = parseTimestampMs(updatedAt)
    var harnessId = canonicalHarnessId(s)
    var harness = harnessLabel(s)
    var model = shortModel(s.model)
    var spec = model ? (harness + " · " + model) : harness
    var contextPct = 0
    var maxCtx = Number(s.context_window_tokens || 0)
    var curCtx = Number((s.latest_provider_usage && s.latest_provider_usage.context_tokens) || 0)
    if (maxCtx > 0 && curCtx > 0) {
      contextPct = Math.min(100, Math.round((curCtx * 100) / maxCtx))
    }

    out.push({
      id: String(s.session_id),
      title: title,
      projectId: pid,
      projectName: projectName,
      harnessId: harnessId,
      harness: harness,
      model: model,
      spec: spec,
      state: state,
      stateLabel: state,
      group: sessionGroup(state, false),
      groupLabel: groupLabel(sessionGroup(state, false)),
      machineStatus: String(s.machine_status || "dehydrated"),
      currentTurnId: String(s.current_turn_id || ""),
      latestTurnId: String(s.latest_terminal_turn_id || ""),
      latestTurnStatus: String(s.latest_terminal_turn_status || ""),
      authRequired: isAuthRequired(s),
      awake: String(s.machine_status || "") === "hydrated",
      canWake: String(s.machine_status || "dehydrated") === "dehydrated",
      canStop: state !== "running" && String(s.machine_status || "") === "hydrated",
      unread: false,
      contextPct: contextPct,
      updatedAt: String(updatedAt),
      updatedMs: updatedMs
    })
  }

  out = applyReviewed(out, reviewedMap || null)

  return { ok: true, sessions: out, projects: rawProjects }
}

function parseBillingPayload(raw) {
  if (!raw || !String(raw).trim()) return { ok: false }
  try {
    var obj = JSON.parse(String(raw))
    if (!obj || typeof obj !== "object") return { ok: false }
    if (typeof obj.balance_usd_nanos === "number") {
      return {
        ok: true,
        balanceUsdNanos: obj.balance_usd_nanos,
        creditsText: formatCredits(obj.balance_usd_nanos)
      }
    }
    return { ok: false }
  } catch (e) {
    return { ok: false }
  }
}

function filterSessions(sessions, query) {
  if (!Array.isArray(sessions)) return []
  var q = String(query || "").trim().toLowerCase()
  if (!q) return sessions
  var terms = q.split(/\s+/)
  var out = []
  for (var i = 0; i < sessions.length; i++) {
    var s = sessions[i]
    var hay = (
      s.title + " " + s.id + " " + s.projectName + " " +
      s.harness + " " + s.model + " " + s.stateLabel + (s.unread ? " unread" : "")
    ).toLowerCase()
    var matched = true
    for (var t = 0; t < terms.length; t++) {
      if (hay.indexOf(terms[t]) === -1) {
        matched = false
        break
      }
    }
    if (matched) out.push(s)
  }
  return out
}

function summaryStats(sessions, creditsText) {
  var list = Array.isArray(sessions) ? sessions : []
  var running = 0
  var auth = 0
  var waking = 0
  var idle = 0
  var error = 0
  var unread = 0
  for (var i = 0; i < list.length; i++) {
    var st = list[i].state
    if (st === "running") running++
    else if (st === "sign-in") auth++
    else if (st === "waking") waking++
    else if (st === "idle") idle++
    else if (st === "error") error++
    if (list[i].unread) unread++
  }

  var badgeLabel = ""
  var badgeUrgent = false
  if (running > 0) badgeLabel = String(running)
  else if (auth > 0 || error > 0) { badgeLabel = "!"; badgeUrgent = true }
  else if (waking > 0) badgeLabel = "…"
  else if (unread > 0) badgeLabel = String(unread)

  var parts = []
  if (running > 0) parts.push(running + " running")
  if (auth > 0) parts.push(auth + " sign-in")
  if (error > 0) parts.push(error + " error")
  if (unread > 0) parts.push(unread + " unread")
  if (waking > 0) parts.push(waking + " waking")
  if (idle > 0) parts.push(idle + " idle")
  if (parts.length === 0) {
    parts.push(list.length === 0 ? "no sessions" : (list.length + " asleep"))
  }

  var heroParts = parts.filter(function(p, idx) {
    if (p.indexOf(" idle") !== -1 && idx >= 2) return false
    return idx < 3
  })
  var heroMeta = heroParts.join(" · ")
  var tooltipParts = ["Barad"].concat(parts)
  if (creditsText) tooltipParts.push(creditsText)

  return {
    total: list.length,
    running: running,
    auth: auth,
    waking: waking,
    idle: idle,
    error: error,
    unread: unread,
    needsAttention: auth > 0 || error > 0,
    badgeUrgent: badgeUrgent,
    hasActive: running > 0 || waking > 0,
    hasUnread: unread > 0,
    badgeLabel: badgeLabel,
    heroMeta: heroMeta,
    barTooltip: tooltipParts.join(" · ")
  }
}

function diffNotifications(prevById, nextSessions) {
  if (!prevById || typeof prevById !== "object" || !Array.isArray(nextSessions)) return []
  var alerts = []
  for (var i = 0; i < nextSessions.length; i++) {
    var s = nextSessions[i]
    var prev = prevById[s.id]
    if (!prev) continue

    if (prev.state === "running" && s.state !== "running" && s.state !== "waking") {
      if (s.state === "sign-in") {
        alerts.push({
          id: s.id,
          sessionTitle: s.title,
          urgency: "normal",
          title: "Barad · Sign-in required",
          body: s.title + " (" + s.harness + ") needs harness authentication."
        })
      } else if (s.latestTurnStatus === "failed" || s.state === "error") {
        alerts.push({
          id: s.id,
          sessionTitle: s.title,
          urgency: "critical",
          title: "Barad · Error",
          body: s.title + " stopped with an error."
        })
      } else {
        alerts.push({
          id: s.id,
          sessionTitle: s.title,
          urgency: "normal",
          title: "Barad · Turn finished",
          body: s.title + " (" + s.harness + ") — unread"
        })
      }
    } else if (prev.state !== "sign-in" && s.state === "sign-in") {
      alerts.push({
        id: s.id,
        sessionTitle: s.title,
        urgency: "normal",
        title: "Barad · Sign-in required",
        body: s.title + " (" + s.harness + ") is waiting for sign-in."
      })
    }
  }
  return alerts
}

function validatePortSpec(raw) {
  var s = String(raw || "").trim()
  if (!s) return { ok: false, error: "Enter a port (e.g. 3000 or 8080:3000)" }
  var tokens = s.split(/[\s,]+/).filter(function(tok) { return tok !== "" })
  if (tokens.length === 0) return { ok: false, error: "Enter a port (e.g. 3000 or 8080:3000)" }
  for (var i = 0; i < tokens.length; i++) {
    var parts = tokens[i].split(":")
    if (parts.length !== 1 && parts.length !== 2) {
      return { ok: false, error: "Invalid port spec: " + tokens[i] }
    }
    for (var j = 0; j < parts.length; j++) {
      if (!/^\d+$/.test(parts[j])) {
        return { ok: false, error: "Port must be a number: " + tokens[i] }
      }
      var p = parseInt(parts[j], 10)
      var allowZero = (parts.length === 2 && j === 0)
      if ((allowZero ? p < 0 : p < 1) || p > 65535) {
        return { ok: false, error: "Port out of range: " + tokens[i] }
      }
    }
  }
  return { ok: true, ports: tokens }
}
