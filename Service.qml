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
  readonly property string installGuideUrl: "https://github.com/barad-io/barad-omarchy#dependencies"
  readonly property string webBaseUrl: normalizeBaseUrl(setting("webBaseUrl", "https://app.barad.io"))
  readonly property bool busy: sessionsProc.running || controlProc.running

  // Hard output budgets and wall-clock deadlines for background CLI commands so
  // oversized responses or stalled processes cannot pressure shell memory or
  // hold refresh/control operations open.
  readonly property int sessionsMaxChars: 524288
  readonly property int billingMaxChars: 65536
  readonly property int stderrMaxChars: 16384
  readonly property int sessionsTimeoutMs: 15000
  readonly property int billingTimeoutMs: 15000
  readonly property int controlTimeoutMs: 30000

  property var _prevStateById: null
  property double _lastBillingMs: 0
  property bool _sessionsExited: false
  property bool _pendingRefresh: false
  property string _sessionsOutBuf: ""
  property string _sessionsErrBuf: ""
  property bool _sessionsOverflow: false
  property bool _sessionsTimedOut: false
  property string _billingOutBuf: ""
  property bool _billingOverflow: false
  property bool _billingTimedOut: false
  property string _controlErrBuf: ""
  property bool _controlTimedOut: false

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

  function abortProcess(proc) {
    if (!proc || !proc.running) return
    try { proc.signal(9) } catch (e) {}
    proc.running = false
  }

  function refresh(forceBilling) {
    if (sessionsProc.running) {
      _pendingRefresh = true
      return
    }
    _pendingRefresh = false
    _sessionsExited = false
    _sessionsOutBuf = ""
    _sessionsErrBuf = ""
    _sessionsOverflow = false
    _sessionsTimedOut = false
    refreshing = true
    sessionsProc.command = [baradCmd, "sessions", "list", "--with-projects", "--json"]
    sessionsProc.running = true
    sessionsTimeoutTimer.restart()

    const now = Date.now()
    if (forceBilling === true || _lastBillingMs === 0 || (now - _lastBillingMs) > 300000) {
      refreshBilling()
    }
  }

  function refreshBilling() {
    if (billingProc.running || !installed) return
    _billingOutBuf = ""
    _billingOverflow = false
    _billingTimedOut = false
    billingProc.command = [baradCmd, "billing", "status", "--json"]
    billingProc.running = true
    billingTimeoutTimer.restart()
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

  function openWeb(session) {
    const url = (session && session.id)
      ? (webBaseUrl + "/?session=" + encodeURIComponent(session.id))
      : webBaseUrl
    Qt.openUrlExternally(url)
  }

  function runControl(argv, statusMsg) {
    if (controlProc.running) return
    _controlErrBuf = ""
    _controlTimedOut = false
    flashAction(statusMsg)
    controlProc.command = argv
    controlProc.running = true
    controlTimeoutTimer.restart()
  }

  function wakeSession(session) {
    if (!session || !session.id) return
    runControl([baradCmd, "sessions", "wake", session.id], "Waking " + session.title + "…")
  }

  function stopSession(session) {
    if (!session || !session.id) return
    runControl([baradCmd, "sessions", "stop", session.id], "Stopping " + session.title + "…")
  }

  function markAllRead() {
    runControl([baradCmd, "sessions", "read", "--all"], "Marking all sessions read…")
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
    if (_sessionsTimedOut) {
      _pendingRefresh = false
      lastError = "barad timed out after " + Math.round(sessionsTimeoutMs / 1000) + "s"
      return
    }
    if (_sessionsOverflow) {
      _pendingRefresh = false
      lastError = "barad response exceeded output limit"
      return
    }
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
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        if (root._sessionsOverflow || root._sessionsTimedOut) return
        const s = String(chunk || "")
        if (root._sessionsOutBuf.length + s.length > root.sessionsMaxChars) {
          root._sessionsOverflow = true
          root._sessionsOutBuf = ""
          root.abortProcess(sessionsProc)
          return
        }
        root._sessionsOutBuf += s
      }
    }
    stderr: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        const rem = root.stderrMaxChars - root._sessionsErrBuf.length
        if (rem <= 0) return
        const s = String(chunk || "")
        root._sessionsErrBuf += (s.length > rem ? s.slice(0, rem) : s)
      }
    }
    onExited: function(exitCode) {
      sessionsTimeoutTimer.stop()
      const outText = root._sessionsOutBuf
      const errText = root._sessionsErrBuf
      root._sessionsOutBuf = ""
      root._sessionsErrBuf = ""
      root.handleSessionsFinished(exitCode, outText, errText)
    }
    onRunningChanged: {
      if (!running) {
        sessionsTimeoutTimer.stop()
        if (!root._sessionsExited && root.refreshing) {
          root._sessionsOutBuf = ""
          root._sessionsErrBuf = ""
          if (root._sessionsTimedOut) {
            root._sessionsExited = true
            root.refreshing = false
            root.loaded = true
            root._pendingRefresh = false
            root.lastError = "barad timed out after " + Math.round(root.sessionsTimeoutMs / 1000) + "s"
          } else if (root._sessionsOverflow) {
            root._sessionsExited = true
            root.refreshing = false
            root.loaded = true
            root._pendingRefresh = false
            root.lastError = "barad response exceeded output limit"
          } else {
            root.markNotInstalled()
          }
        }
      }
    }
  }

  Timer {
    id: sessionsTimeoutTimer
    interval: root.sessionsTimeoutMs
    repeat: false
    onTriggered: {
      if (!sessionsProc.running) return
      root._sessionsTimedOut = true
      root._sessionsOutBuf = ""
      root.abortProcess(sessionsProc)
    }
  }

  Process {
    id: billingProc
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        if (root._billingOverflow || root._billingTimedOut) return
        const s = String(chunk || "")
        if (root._billingOutBuf.length + s.length > root.billingMaxChars) {
          root._billingOverflow = true
          root._billingOutBuf = ""
          root.abortProcess(billingProc)
          return
        }
        root._billingOutBuf += s
      }
    }
    onExited: function(exitCode) {
      billingTimeoutTimer.stop()
      const outText = root._billingOutBuf
      root._billingOutBuf = ""
      if (exitCode !== 0 || root._billingOverflow || root._billingTimedOut) return
      const parsed = Model.parseBillingPayload(outText)
      if (parsed.ok) {
        root.creditsText = parsed.creditsText
        root._lastBillingMs = Date.now()
      }
    }
    onRunningChanged: {
      if (!running) {
        billingTimeoutTimer.stop()
        root._billingOutBuf = ""
      }
    }
  }

  Timer {
    id: billingTimeoutTimer
    interval: root.billingTimeoutMs
    repeat: false
    onTriggered: {
      if (!billingProc.running) return
      root._billingTimedOut = true
      root._billingOutBuf = ""
      root.abortProcess(billingProc)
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
    stderr: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        const rem = root.stderrMaxChars - root._controlErrBuf.length
        if (rem <= 0) return
        const s = String(chunk || "")
        root._controlErrBuf += (s.length > rem ? s.slice(0, rem) : s)
      }
    }
    onExited: function(exitCode) {
      controlTimeoutTimer.stop()
      const errText = root._controlErrBuf
      root._controlErrBuf = ""
      if (root._controlTimedOut) {
        root.lastError = "barad command timed out after " + Math.round(root.controlTimeoutMs / 1000) + "s"
        root.actionStatus = ""
      } else if (exitCode !== 0) {
        root.lastError = root.firstLine(errText || ("command failed (" + exitCode + ")"))
        root.actionStatus = ""
      } else {
        root.lastError = ""
      }
      prefsFile.reload()
      root.refresh(false)
    }
    onRunningChanged: {
      if (!running) {
        controlTimeoutTimer.stop()
        root._controlErrBuf = ""
      }
    }
  }

  Timer {
    id: controlTimeoutTimer
    interval: root.controlTimeoutMs
    repeat: false
    onTriggered: {
      if (!controlProc.running) return
      root._controlTimedOut = true
      root._controlErrBuf = ""
      root.abortProcess(controlProc)
      root.lastError = "barad command timed out after " + Math.round(root.controlTimeoutMs / 1000) + "s"
      root.actionStatus = ""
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
