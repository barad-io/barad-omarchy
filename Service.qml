import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Background service owned by the Barad bar widget. Polls `barad` CLI JSON
// endpoints cleanly without storing any credentials inside QML and drives
// terminal/web/wake/stop/tunnel actions safely via argv arrays.
Item {
  id: root

  property var settings: ({})
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property bool panelOpen: false

  property bool installed: true
  property bool authenticated: true
  property bool loaded: false
  property bool refreshing: false
  property var _rawSessions: []
  property var _reviewedById: null
  readonly property var sessions: Model.applyReviewed(_rawSessions, _reviewedById)
  property string creditsText: ""
  property string actionStatus: ""
  property string lastError: ""

  readonly property string prefsPath: {
    const xdg = Quickshell.env("XDG_CONFIG_HOME")
    const base = (xdg && xdg.length > 0) ? xdg : ((Quickshell.env("HOME") || "") + "/.config")
    return base + "/barad/prefs.json"
  }

  readonly property var summary: Model.summaryStats(sessions, creditsText)
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 20, 10, 300)
  readonly property bool notifyOnComplete: Model.toBool(setting("notifyOnComplete", true), true)
  readonly property string configuredBinary: String(setting("baradBinary", "") || "").trim()
  readonly property string baradCmd: configuredBinary !== "" ? configuredBinary : "barad"
  readonly property string installCommand: "curl -fsSL https://github.com/barad-io/barad/releases/latest/download/install.sh | sh"
  readonly property string webBaseUrl: normalizeBaseUrl(setting("webBaseUrl", "https://app.barad.io"))
  readonly property bool busy: sessionsProc.running || controlProc.running

  property var _prevStateById: null
  property double _lastBillingMs: 0
  property bool _sessionsExited: false
  property bool _pendingRefresh: false

  function setting(name, fallback) {
    const value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, minVal, maxVal) {
    let n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    if (n < minVal) n = minVal
    if (n > maxVal) n = maxVal
    return n
  }

  function omarchyBin(name) {
    return omarchyPath !== "" ? (omarchyPath + "/bin/" + name) : name
  }

  function normalizeBaseUrl(raw) {
    let s = String(raw || "https://app.barad.io").trim()
    while (s.endsWith("/")) s = s.slice(0, -1)
    return s || "https://app.barad.io"
  }

  function flashAction(msg) {
    actionStatus = String(msg || "")
    if (actionStatus !== "") actionClearTimer.restart()
  }

  function refresh(forceBilling) {
    if (sessionsProc.running) {
      _pendingRefresh = true
      return
    }
    _pendingRefresh = false
    _sessionsExited = false
    refreshing = true
    sessionsProc.command = [baradCmd, "sessions", "list", "--with-projects", "--json"]
    sessionsProc.running = true

    const now = Date.now()
    if (forceBilling === true || _lastBillingMs === 0 || (now - _lastBillingMs) > 300000) {
      refreshBilling()
    }
  }

  function refreshBilling() {
    if (billingProc.running || !installed) return
    billingProc.command = [baradCmd, "billing", "status", "--json"]
    billingProc.running = true
  }

  function sessionAppId(kind, sessionId) {
    let clean = String(sessionId || "").replace(/[^A-Za-z0-9_-]/g, "")
    if (!clean || !/^[A-Za-z]/.test(clean)) clean = "s-" + clean
    return kind === "tui"
      ? ("TUI.barad." + clean)
      : ("TUI.barad." + kind + "." + clean)
  }

  function launchTerminal(title, argv, appId) {
    const cmd = [omarchyBin("omarchy-launch-tui"), "--app-id=" + (appId || "TUI.barad"), "--title=" + title].concat(argv)
    Quickshell.execDetached(cmd)
  }

  function launchOrFocusTerminal(appId, title, argv) {
    const cmd = [omarchyBin("omarchy-launch-or-focus-tui"), "--app-id=" + appId, "--title=" + title].concat(argv)
    Quickshell.execDetached(cmd)
  }

  function attachSession(session) {
    if (!session || !session.id) return
    launchOrFocusTerminal(sessionAppId("tui", session.id), "Barad · " + session.title, [baradCmd, session.id])
  }

  function openShell(session) {
    if (!session || !session.id) return
    launchOrFocusTerminal(sessionAppId("shell", session.id), "Shell · " + session.title, [baradCmd, "shell", session.id])
  }

  function openTunnel(session, portSpec) {
    if (!session || !session.id) return { ok: false, error: "No session selected" }
    const check = Model.validatePortSpec(portSpec)
    if (!check.ok) return check
    const argv = [baradCmd, "tunnel", session.id].concat(check.ports)
    launchTerminal("Tunnel · " + session.title + " (" + check.ports.join(" ") + ")", argv, sessionAppId("tunnel", session.id))
    flashAction("Forwarding " + check.ports.join(", ") + " for " + session.title)
    return { ok: true }
  }

  function newSession() {
    launchTerminal("Barad", [baradCmd], "TUI.barad")
  }

  function login() {
    launchOrFocusTerminal("TUI.barad.login", "Barad Login", [baradCmd, "login"])
    flashAction("Approve sign-in in your browser, then refresh")
  }

  function copyInstallCommand() {
    Quickshell.execDetached(["wl-copy", "--", installCommand])
    flashAction("Copied install command — run it in a terminal, then refresh")
  }

  function openWeb(session) {
    const url = (session && session.id)
      ? (webBaseUrl + "/?session=" + encodeURIComponent(session.id))
      : webBaseUrl
    Qt.openUrlExternally(url)
  }

  function wakeSession(session) {
    if (!session || !session.id || controlProc.running) return
    flashAction("Waking " + session.title + "…")
    controlProc.command = [baradCmd, "sessions", "wake", session.id]
    controlProc.running = true
  }

  function stopSession(session) {
    if (!session || !session.id || controlProc.running) return
    flashAction("Stopping " + session.title + "…")
    controlProc.command = [baradCmd, "sessions", "stop", session.id]
    controlProc.running = true
  }

  function markAllRead() {
    if (controlProc.running) return
    flashAction("Marking all sessions read…")
    controlProc.command = [baradCmd, "sessions", "read", "--all"]
    controlProc.running = true
  }

  function sendNotification(alert) {
    if (!notifyOnComplete || !alert) return
    const iconUrl = String(Qt.resolvedUrl("assets/barad-mark.svg"))
    const iconPath = iconUrl.indexOf("file://") === 0 ? decodeURIComponent(iconUrl.slice(7)) : ""
    const argv = [
      omarchyBin("omarchy-notification-send"),
      "--app-name", "Barad",
      "-u", alert.urgency || "normal"
    ]
    if (iconPath !== "") {
      argv.push("--image", iconPath)
    }
    argv.push(alert.title, alert.body)
    if (alert.id) {
      const winTitle = "Barad · " + (alert.sessionTitle || alert.id)
      argv.push("--exec", omarchyBin("omarchy-launch-or-focus-tui"), "--app-id=" + sessionAppId("tui", alert.id), "--title=" + winTitle, baradCmd, alert.id)
    }
    Quickshell.execDetached(argv)
  }

  function markNotInstalled() {
    refreshing = false
    loaded = true
    installed = false
    authenticated = false
    _rawSessions = []
    creditsText = ""
    lastError = ""
  }

  function handleSessionsFinished(exitCode, stdoutText, stderrText) {
    _sessionsExited = true
    refreshing = false
    loaded = true
    const errText = String(stderrText || "").trim()
    const outText = String(stdoutText || "").trim()

    if (exitCode !== 0) {
      const low = (errText + " " + outText).toLowerCase()
      if (exitCode === 127 || low.indexOf("no such file") !== -1 || low.indexOf("not found") !== -1 || low.indexOf("failed to start") !== -1) {
        markNotInstalled()
        return
      }
      installed = true
      if (low.indexOf("signed out") !== -1 || low.indexOf("barad login") !== -1 || low.indexOf("unauthorized") !== -1 || low.indexOf("401") !== -1) {
        authenticated = false
        _rawSessions = []
        creditsText = ""
        lastError = ""
        return
      }
      lastError = errText !== "" ? firstLine(errText) : ("barad exited with code " + exitCode)
      return
    }

    const parsed = Model.parseSessionsPayload(outText, _reviewedById)
    if (!parsed.ok) {
      lastError = "Could not parse sessions (" + parsed.error + ")"
      return
    }

    installed = true
    authenticated = true
    lastError = ""
    prefsFile.reload()

    if (_prevStateById !== null) {
      const alerts = Model.diffNotifications(_prevStateById, parsed.sessions)
      for (let a = 0; a < alerts.length; a++) {
        sendNotification(alerts[a])
      }
    }
    const nextMap = {}
    for (let i = 0; i < parsed.sessions.length; i++) {
      nextMap[parsed.sessions[i].id] = parsed.sessions[i]
    }
    _prevStateById = nextMap
    _rawSessions = parsed.sessions

    if (_pendingRefresh) {
      _pendingRefresh = false
      Qt.callLater(function() { root.refresh(false) })
    }
  }

  function firstLine(text) {
    const line = String(text || "").replace(/\r/g, "").split("\n")[0].trim()
    return line.length > 120 ? line.substring(0, 117) + "…" : line
  }

  Process {
    id: sessionsProc
    stdout: StdioCollector { id: sessionsOut; waitForEnd: true }
    stderr: StdioCollector { id: sessionsErr; waitForEnd: true }
    onExited: function(exitCode) {
      root.handleSessionsFinished(exitCode, sessionsOut.text, sessionsErr.text)
    }
    onRunningChanged: {
      if (!running && !root._sessionsExited && root.refreshing) {
        root.markNotInstalled()
      }
    }
  }

  Process {
    id: billingProc
    stdout: StdioCollector { id: billingOut; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) return
      const parsed = Model.parseBillingPayload(billingOut.text)
      if (parsed.ok) {
        root.creditsText = parsed.creditsText
        root._lastBillingMs = Date.now()
      }
    }
  }

  FileView {
    id: prefsFile
    path: root.prefsPath
    watchChanges: true
    printErrors: false
    onLoaded: root._reviewedById = Model.parseReviewedPrefs(text())
    onLoadFailed: root._reviewedById = null
    onFileChanged: reload()
  }

  Process {
    id: controlProc
    stderr: StdioCollector { id: controlErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.lastError = root.firstLine(controlErr.text || ("command failed (" + exitCode + ")"))
        root.actionStatus = ""
      } else {
        root.lastError = ""
      }
      prefsFile.reload()
      root.refresh(false)
    }
  }

  Timer {
    id: actionClearTimer
    interval: 4000
    repeat: false
    onTriggered: root.actionStatus = ""
  }

  // Fast cadence while the popup is open or a cloud agent is running/waking;
  // relaxed cadence when everything is idle.
  Timer {
    id: pollTimer
    interval: (root.panelOpen || root.summary.hasActive)
      ? Math.min(4000, root.refreshIntervalSec * 1000)
      : (root.refreshIntervalSec * 1000)
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }
}
