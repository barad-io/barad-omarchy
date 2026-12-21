pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Barad bar widget and keyboard-navigable popup panel for Omarchy 4.5 / 4.6+.
// Renders a crisp monochrome Barad hardware mark in the bar (plus active count
// on horizontal bars) and opens a native themed panel with real harness marks,
// live status badges, inline port tunneling, and full keyboard navigation.
Panel {
  id: root
  moduleName: "io.barad.omarchy"
  ipcTarget: "io.barad.omarchy"
  manageIpc: false

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property int selectedIndex: 0
  property bool cursorActive: false
  property string filterQuery: ""
  property string tunnelSessionId: ""
  property string tunnelPortDraft: "3000"
  property string tunnelError: ""
  property double clockNowMs: Date.now()

  readonly property Item panelFlick: panel.loadedContent ? panel.loadedContent.panelFlick : null
  readonly property Item sessionColumn: panel.loadedContent ? panel.loadedContent.sessionColumn : null

  readonly property bool vertical: bar ? bar.vertical : false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color popupBg: Commons.Color.popups.background
  readonly property bool isLightPopup: Commons.Util.luminance(popupBg) >= 0.5
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color warning: Commons.Color.warning
  readonly property color dim: Qt.alpha(foreground, isLightPopup ? 0.60 : 0.58)
  readonly property color subtle: Qt.alpha(foreground, isLightPopup ? 0.44 : 0.42)
  readonly property string fontFamily: bar ? bar.fontFamily : Commons.Style.font.family
  readonly property bool showCountSetting: Model.toBool(setting("showCount", true), true)

  readonly property var filteredSessions: Model.filterSessions(svc.sessions, filterQuery)
  readonly property var groupCounts: {
    const counts = { "needs-you": 0, "running": 0, "resting": 0 }
    for (let i = 0; i < filteredSessions.length; i++) {
      const g = filteredSessions[i].group || "resting"
      counts[g] = (counts[g] || 0) + 1
    }
    return counts
  }

  readonly property string barLabelText: (!vertical && showCountSetting && svc.installed && svc.authenticated)
    ? svc.summary.badgeLabel
    : ""
  readonly property color badgeColor: svc.summary.needsAttention
    ? urgent
    : (svc.summary.hasActive ? "#ff5d38" : accent)
  readonly property bool showIconBadge: svc.installed && svc.authenticated && (svc.summary.hasActive || svc.summary.needsAttention || svc.summary.hasUnread)
  readonly property color barIconColor: (svc.installed && svc.authenticated)
    ? root.barForeground
    : Qt.alpha(root.barForeground, 0.50)

  function harnessIconUrl(harnessId) {
    if (!harnessId) return ""
    const tone = root.isLightPopup ? "light" : "dark"
    return Qt.resolvedUrl("assets/" + harnessId + "-" + tone + ".svg")
  }

  function selectedSession() {
    if (filteredSessions.length === 0) return null
    const idx = Math.max(0, Math.min(selectedIndex, filteredSessions.length - 1))
    return filteredSessions[idx]
  }

  function ensureSelection() {
    if (filteredSessions.length === 0) {
      selectedIndex = 0
      return
    }
    if (selectedIndex < 0) selectedIndex = 0
    if (selectedIndex >= filteredSessions.length) selectedIndex = filteredSessions.length - 1
  }

  function moveCursor(dy) {
    if (filteredSessions.length === 0) return
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = Math.max(0, Math.min(filteredSessions.length - 1, selectedIndex))
      scrollSelectedIntoView()
      return
    }
    selectedIndex = Math.max(0, Math.min(filteredSessions.length - 1, selectedIndex + dy))
    scrollSelectedIntoView()
  }

  function scrollSelectedIntoView() {
    if (!panelFlick || !sessionColumn || selectedIndex < 0 || selectedIndex >= sessionColumn.children.length) return
    const item = sessionColumn.children[selectedIndex]
    if (!item) return
    Qt.callLater(function() {
      if (!item || !panelFlick) return
      const margin = Commons.Style.space(8)
      const pt = item.mapToItem(panelFlick.contentItem, 0, 0)
      const top = pt.y
      const bottom = top + item.height
      const viewTop = panelFlick.contentY
      const viewBottom = viewTop + panelFlick.height
      const maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < viewTop + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > viewBottom - margin) panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  function beginTunnelFor(session) {
    if (!session || !session.id) return
    tunnelError = ""
    if (tunnelSessionId === session.id) {
      tunnelSessionId = ""
    } else {
      tunnelPortDraft = "3000"
      tunnelSessionId = session.id
    }
  }

  function submitTunnelFor(session, rawPorts) {
    const res = svc.openTunnel(session, rawPorts)
    if (!res.ok) {
      tunnelError = res.error || "Invalid port"
      return
    }
    tunnelError = ""
    tunnelSessionId = ""
    root.close()
  }

  function statusStyle(session) {
    const st = session ? session.state : ""
    if (st === "running") return { pill: "RUNNING", color: root.accent, dot: true, urgent: false, pulse: true }
    if (st === "sign-in") return { pill: "SIGN-IN", color: root.urgent, dot: true, urgent: true, pulse: false }
    if (st === "error") return { pill: "ERROR", color: root.urgent, dot: true, urgent: true, pulse: false }
    if (st === "waking") return { pill: "WAKING", color: root.warning, dot: true, urgent: false, pulse: true }
    if (st === "saving") return { pill: "SAVING", color: root.warning, dot: true, urgent: false, pulse: false }
    if (session && session.unread) return { pill: "UNREAD", color: root.accent, dot: false, urgent: false, pulse: false }
    return { pill: "", color: root.dim, dot: false, urgent: false, pulse: false }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: {
    if (opened) {
      cursorActive = false
      selectedIndex = 0
      tunnelSessionId = ""
      tunnelError = ""
      clockNowMs = Date.now()
      if (panelFlick) panelFlick.contentY = 0
      svc.refresh(true)
      Qt.callLater(function() {
        if (panel.loadedContent) panel.loadedContent.forceActiveFocus()
      })
    } else {
      filterQuery = ""
      tunnelSessionId = ""
      tunnelError = ""
    }
  }

  onFilteredSessionsChanged: ensureSelection()

  Service {
    id: svc
    panelOpen: root.opened
    settings: root.settings
    omarchyPath: root.omarchyPath
  }

  Timer {
    interval: 30000
    repeat: true
    running: root.opened
    onTriggered: root.clockNowMs = Date.now()
  }

  Commons.ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { svc.refresh(true); return "ok" }
    function status(): string { return svc.summary.barTooltip }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelText: root.barLabelText
    active: root.opened || svc.summary.hasActive || svc.summary.needsAttention || svc.summary.hasUnread
    useActiveColor: svc.summary.badgeUrgent
    activeColor: root.urgent
    tooltipText: root.opened ? "" : svc.summary.barTooltip
    iconComponent: Component {
      BaradIcon {
        iconSize: button.opticalSize
        color: root.barIconColor
        showBadge: root.showIconBadge
        badgeColor: root.badgeColor
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) svc.refresh(true)
      else if (buttonCode === Qt.MiddleButton) svc.newSession()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Commons.Style.space(440))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Commons.Style.space(610))

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias panelFlick: panelFlick
      property alias sessionColumn: sessionColumn
      implicitHeight: rootColumn.implicitHeight
      anchors.fill: parent
      blocked: filterInput.activeFocus || root.tunnelSessionId !== ""

      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveCursor(dy)
      }
      onActivateRequested: {
        if (!svc.installed) return
        if (!svc.authenticated) {
          svc.login()
          root.close()
          return
        }
        const s = root.selectedSession()
        if (s) {
          svc.attachSession(s)
          root.close()
        }
      }
      onCloseRequested: {
        if (root.tunnelSessionId !== "") {
          root.tunnelSessionId = ""
          root.tunnelError = ""
          return
        }
        root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        const s = root.selectedSession()
        if (t === "r" || t === "R") svc.refresh(true)
        else if (t === "n" || t === "N") { svc.newSession(); root.close() }
        else if (t === "l" || t === "L") { svc.login(); root.close() }
        else if ((t === "s" || t === "S") && s) { svc.openShell(s); root.close() }
        else if ((t === "t" || t === "T") && s) { root.beginTunnelFor(s) }
        else if ((t === "w" || t === "W") && s) { svc.openWeb(s); root.close() }
        else if ((t === "m" || t === "M") && svc.summary.hasUnread) { svc.markAllRead() }
        else if (t === "/" && filterBox.visible) { filterInput.forceActiveFocus() }
      }

      Column {
        id: rootColumn
        width: parent.width
        spacing: Commons.Style.space(10)

        // Hero header: authentic Dieter Rams Barad hardware mark, live status,
        // credits pill, and crisp Nerd Font action buttons.
        PanelHero {
          id: hero
          width: parent.width
          title: "Barad"
          meta: !svc.installed
            ? "CLI not installed"
            : (!svc.authenticated
              ? "Sign-in required"
              : (svc.loaded ? svc.summary.heroMeta : "Connecting…"))
          detail: (svc.installed && svc.authenticated && svc.creditsText !== "") ? svc.creditsText : ""
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Component {
            Item {
              readonly property real sz: Commons.Style.space(28)
              width: sz
              height: sz
              implicitWidth: sz
              implicitHeight: sz

              Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("assets/barad-mark.svg")
                sourceSize: Qt.size(Math.round(parent.sz * 2), Math.round(parent.sz * 2))
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
              }

              // Crisp perimeter chamfer matching barad-mark.svg's 18% rounded corners.
              Rectangle {
                anchors.fill: parent
                radius: Math.round(parent.sz * 0.18)
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(root.foreground, root.isLightPopup ? 0.22 : 0.14)
              }

              // Subtle animated vermilion LED pulse while a cloud agent is actively running.
              Rectangle {
                visible: root.opened && svc.summary.hasActive
                width: Math.round(parent.sz * 0.24)
                height: width
                radius: width / 2
                x: Math.round(parent.sz * 0.842 - width / 2)
                y: Math.round(parent.sz * 0.836 - height / 2)
                color: "#ff5d38"

                SequentialAnimation on opacity {
                  running: root.opened && svc.summary.hasActive
                  loops: Animation.Infinite
                  NumberAnimation { from: 0.85; to: 0.10; duration: 900; easing.type: Easing.InOutSine }
                  NumberAnimation { from: 0.10; to: 0.85; duration: 900; easing.type: Easing.InOutSine }
                }
              }
            }
          }
          trailingControl: Component {
            Row {
              spacing: Commons.Style.space(4)

              PanelActionButton {
                visible: svc.installed && svc.authenticated
                iconText: "󰐕"
                tooltipText: "New session / picker (n)"
                foreground: root.foreground
                fontFamily: root.fontFamily
                outlined: true
                onClicked: {
                  svc.newSession()
                  root.close()
                }
              }

              PanelActionButton {
                visible: svc.installed
                iconText: "󰑐"
                tooltipText: "Refresh sessions (r)"
                foreground: root.foreground
                fontFamily: root.fontFamily
                enabled: !svc.refreshing
                onClicked: svc.refresh(true)
              }
            }
          }
        }

        // Inline status or error banner.
        BorderSurface {
          visible: svc.actionStatus !== "" || svc.lastError !== ""
          width: parent.width
          implicitHeight: bannerTxt.implicitHeight + Commons.Style.space(10)
          color: (svc.lastError !== "" && svc.actionStatus === "")
            ? Qt.alpha(root.urgent, 0.10)
            : Qt.alpha(root.foreground, 0.05)
          borderSpec: Commons.Border.flat(
            (svc.lastError !== "" && svc.actionStatus === "") ? Qt.alpha(root.urgent, 0.35) : Qt.alpha(root.foreground, 0.12),
            1
          )
          radius: Commons.Style.cornerRadius

          Text {
            id: bannerTxt
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Commons.Style.space(9)
            anchors.rightMargin: Commons.Style.space(9)
            textFormat: Text.PlainText
            text: svc.actionStatus !== "" ? svc.actionStatus : svc.lastError
            color: (svc.lastError !== "" && svc.actionStatus === "") ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Commons.Style.font.bodySmall
            wrapMode: Text.WordWrap
          }
        }

        // Onboarding: CLI not installed.
        BorderSurface {
          visible: !svc.installed
          width: parent.width
          implicitHeight: installCol.implicitHeight + Commons.Style.space(22)
          color: Qt.alpha(root.foreground, 0.03)
          borderSpec: Commons.Border.controlSpec("normal", root.foreground, root.accent)
          radius: Commons.Style.cornerRadius

          Column {
            id: installCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Commons.Style.space(12)
            spacing: Commons.Style.space(10)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: "Install the Barad CLI to monitor and drive cloud coding agents from your bar."
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.body
              wrapMode: Text.WordWrap
            }

            BorderSurface {
              width: parent.width
              implicitHeight: installCmdText.implicitHeight + Commons.Style.space(16)
              color: Qt.alpha(root.foreground, 0.05)
              borderSpec: Commons.Border.flat(Qt.alpha(root.foreground, 0.10), 1)
              radius: Commons.Style.cornerRadius

              Text {
                id: installCmdText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Commons.Style.space(8)
                textFormat: Text.PlainText
                text: svc.installCommand
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.caption
                wrapMode: Text.WrapAnywhere
              }
            }

            Row {
              spacing: Commons.Style.space(8)

              ChipButton {
                label: "Copy command"
                leadingIcon: "󰆏"
                leadingColor: root.accent
                onClicked: svc.copyInstallCommand()
              }

              ChipButton {
                label: "GitHub Releases"
                trailingIcon: "󰏌"
                onClicked: {
                  Qt.openUrlExternally("https://github.com/barad-io/barad/releases/latest")
                  root.close()
                }
              }

              ChipButton {
                label: "Refresh"
                leadingIcon: "󰑓"
                onClicked: svc.refresh(true)
              }
            }
          }
        }

        // Onboarding: signed out.
        CursorSurface {
          visible: svc.installed && !svc.authenticated
          width: parent.width
          implicitHeight: loginRow.implicitHeight + Commons.Style.space(18)
          bordered: true
          hasCursor: true
          foreground: root.foreground

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              svc.login()
              root.close()
            }
          }

          RowLayout {
            id: loginRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Commons.Style.space(12)
            spacing: Commons.Style.space(10)

            Column {
              Layout.fillWidth: true
              spacing: Commons.Style.space(3)

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: "Sign in to Barad"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.body
                font.bold: true
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: "Runs barad login in your terminal to link this machine."
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.bodySmall
                wrapMode: Text.WordWrap
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "󰅂"
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.heading
            }
          }
        }

        // Sleek filter input (auto-shown once you have more than 4 sessions).
        BorderSurface {
          id: filterBox
          visible: svc.installed && svc.authenticated && svc.sessions.length > 4
          width: parent.width
          implicitHeight: Commons.Style.space(30)
          color: filterInput.activeFocus
            ? Qt.alpha(root.foreground, 0.06)
            : Qt.alpha(root.foreground, 0.03)
          borderSpec: Commons.Border.controlSpec(filterInput.activeFocus ? "focus" : "normal", root.foreground, root.accent)
          radius: Commons.Style.cornerRadius

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Commons.Style.space(9)
            anchors.rightMargin: Commons.Style.space(7)
            spacing: Commons.Style.space(7)

            Text {
              textFormat: Text.PlainText
              text: "󰍉"
              color: filterInput.activeFocus ? root.accent : root.subtle
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.body
            }

            TextInput {
              id: filterInput
              Layout.fillWidth: true
              Layout.fillHeight: true
              verticalAlignment: TextInput.AlignVCenter
              color: root.foreground
              selectionColor: Qt.alpha(root.accent, 0.35)
              selectedTextColor: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.bodySmall
              text: root.filterQuery
              onTextEdited: {
                root.filterQuery = text
                root.selectedIndex = 0
                root.cursorActive = text !== ""
              }
              Keys.onEscapePressed: {
                if (text !== "") {
                  text = ""
                  root.filterQuery = ""
                  keyCatcher.forceActiveFocus()
                } else {
                  root.close()
                }
              }
              Keys.onDownPressed: {
                keyCatcher.forceActiveFocus()
                root.moveCursor(1)
              }
              Keys.onReturnPressed: {
                const s = root.selectedSession()
                if (s) {
                  svc.attachSession(s)
                  root.close()
                }
              }

              Text {
                visible: filterInput.text === ""
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "Filter by name, project, or harness…"
                color: root.subtle
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.bodySmall
              }
            }

            KeyCap {
              visible: filterInput.text === "" && !filterInput.activeFocus
              label: "/"
            }

            PanelActionButton {
              visible: filterInput.text !== ""
              iconText: "✕"
              fontSize: Commons.Style.font.caption
              size: Commons.Style.space(18)
              tooltipText: "Clear filter"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: {
                filterInput.text = ""
                root.filterQuery = ""
                keyCatcher.forceActiveFocus()
              }
            }
          }
        }

        PanelSeparator {
          visible: svc.installed && svc.authenticated
          foreground: root.foreground
        }

        // Session list header + scrollable rows.
        Column {
          visible: svc.installed && svc.authenticated
          width: parent.width
          spacing: Commons.Style.space(6)

          RowLayout {
            visible: root.filterQuery !== "" || root.filteredSessions.length === 0
            width: parent.width
            spacing: Commons.Style.space(8)

            PanelSectionHeader {
              Layout.fillWidth: true
              text: root.filterQuery !== ""
                ? ("MATCHING (" + root.filteredSessions.length + ")")
                : "SESSIONS (0)"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            MarkReadLink {
              visible: root.filterQuery !== "" && svc.summary.hasUnread
            }
          }

          Text {
            visible: svc.loaded && root.filteredSessions.length === 0
            width: parent.width
            topPadding: Commons.Style.space(14)
            bottomPadding: Commons.Style.space(14)
            textFormat: Text.PlainText
            text: root.filterQuery !== ""
              ? "No sessions match \"" + root.filterQuery + "\"."
              : "No active sessions yet. Press + or n to start one."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Commons.Style.font.bodySmall
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
          }

          Flickable {
            id: panelFlick
            visible: root.filteredSessions.length > 0
            width: parent.width
            height: Math.min(sessionColumn.implicitHeight, Commons.Style.space(390))
            contentWidth: width
            contentHeight: sessionColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
              id: sessionColumn
              width: panelFlick.width
              spacing: Commons.Style.space(3)

              Repeater {
                model: root.filteredSessions
                SessionRow {
                  required property var modelData
                  required property int index
                  width: sessionColumn.width
                  session: modelData
                  rowIndex: index
                  sectionTitle: root.filterQuery === "" && modelData && (index === 0 || !root.filteredSessions[index - 1] || root.filteredSessions[index - 1].group !== modelData.group)
                    ? (modelData.groupLabel + " (" + (root.groupCounts[modelData.group] || 0) + ")")
                    : ""
                  showSectionDivider: sectionTitle !== "" && index > 0
                  showMarkRead: sectionTitle !== "" && !!modelData && modelData.group === "needs-you" && svc.summary.hasUnread
                  onTunnelDismissed: keyCatcher.forceActiveFocus()
                }
              }
            }
          }
        }

        PanelSeparator {
          visible: svc.installed && svc.authenticated
          foreground: root.foreground
        }

        // Footer bar: tactile miniature keycaps + Open Web link.
        RowLayout {
          visible: svc.installed && svc.authenticated
          width: parent.width
          spacing: Commons.Style.space(8)

          Row {
            Layout.fillWidth: true
            spacing: Commons.Style.space(10)

            KeyHint { keyLabel: "↵"; desc: "attach" }
            KeyHint { keyLabel: "s"; desc: "shell" }
            KeyHint { keyLabel: "t"; desc: "tunnel" }
            KeyHint { keyLabel: "w"; desc: "web" }
          }

          Item {
            implicitWidth: webFooterRow.implicitWidth
            implicitHeight: webFooterRow.implicitHeight

            Row {
              id: webFooterRow
              spacing: Commons.Style.space(4)

              Text {
                textFormat: Text.PlainText
                text: "Web"
                color: webFooterHover.containsMouse ? root.foreground : root.dim
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.caption
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                text: "󰏌"
                color: webFooterHover.containsMouse ? root.accent : root.subtle
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.caption
              }
            }

            MouseArea {
              id: webFooterHover
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                svc.openWeb(null)
                root.close()
              }
            }
          }
        }
      }
    }
  }

  component ChipButton: CursorSurface {
    id: chip
    property string label: ""
    property string leadingIcon: ""
    property color leadingColor: root.dim
    property string trailingIcon: ""
    signal clicked()

    implicitWidth: chipRow.implicitWidth + Commons.Style.space(18)
    implicitHeight: Commons.Style.space(28)
    bordered: true
    hasCursor: chipHover.containsMouse
    foreground: root.foreground

    MouseArea {
      id: chipHover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.clicked()
    }

    Row {
      id: chipRow
      anchors.centerIn: parent
      spacing: Commons.Style.space(5)

      Text {
        visible: chip.leadingIcon !== ""
        textFormat: Text.PlainText
        text: chip.leadingIcon
        color: chip.leadingColor
        font.family: root.fontFamily
        font.pixelSize: Commons.Style.font.bodySmall
      }

      Text {
        textFormat: Text.PlainText
        text: chip.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Commons.Style.font.bodySmall
        font.bold: true
      }

      Text {
        visible: chip.trailingIcon !== ""
        textFormat: Text.PlainText
        text: chip.trailingIcon
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Commons.Style.font.bodySmall
      }
    }
  }

  component MarkReadLink: Item {
    implicitWidth: markReadRow.implicitWidth
    implicitHeight: markReadRow.implicitHeight

    Row {
      id: markReadRow
      spacing: Commons.Style.space(4)
      Text {
        textFormat: Text.PlainText
        text: "󰄬"
        color: markReadHover.containsMouse ? root.accent : root.subtle
        font.family: root.fontFamily
        font.pixelSize: Commons.Style.font.caption
      }
      Text {
        textFormat: Text.PlainText
        text: "Mark read"
        color: markReadHover.containsMouse ? root.foreground : root.dim
        font.family: root.fontFamily
        font.pixelSize: Commons.Style.font.caption
        font.bold: true
      }
    }

    MouseArea {
      id: markReadHover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      enabled: !svc.busy
      onClicked: svc.markAllRead()
    }
  }

  component KeyCap: BorderSurface {
    property string label: ""
    implicitWidth: Math.max(Commons.Style.space(16), capTxt.implicitWidth + Commons.Style.space(8))
    implicitHeight: Commons.Style.space(16)
    color: Qt.alpha(root.foreground, 0.05)
    borderSpec: Commons.Border.flat(Qt.alpha(root.foreground, 0.16), 1)
    radius: Math.max(2, Math.min(Commons.Style.cornerRadius, 3))

    Text {
      id: capTxt
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: parent.label
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Math.max(9, Commons.Style.font.caption - 1)
      font.bold: true
    }
  }

  component KeyHint: Row {
    property string keyLabel: ""
    property string desc: ""
    spacing: Commons.Style.space(4)

    KeyCap {
      anchors.verticalCenter: parent.verticalCenter
      label: parent.keyLabel
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: parent.desc
      color: root.subtle
      font.family: root.fontFamily
      font.pixelSize: Commons.Style.font.caption
    }
  }

  component SessionRow: Column {
    id: rowWrap
    property var session: null
    property int rowIndex: 0
    property string sectionTitle: ""
    property bool showSectionDivider: false
    property bool showMarkRead: false
    signal tunnelDismissed()

    readonly property bool isSelected: root.cursorActive && root.selectedIndex === rowIndex
    readonly property bool isTunnelOpen: session !== null && root.tunnelSessionId === session.id
    readonly property bool showActions: rowHover.containsMouse || isSelected || isTunnelOpen
    readonly property bool isAsleep: session !== null && session.state === "asleep"
    readonly property bool isUnread: session !== null && session.unread === true
    readonly property var st: root.statusStyle(session)
    readonly property bool isUrgent: st.urgent
    readonly property string pillText: st.pill
    readonly property color pillColor: st.color
    readonly property string harnessSrc: session ? root.harnessIconUrl(session.harnessId) : ""

    spacing: Commons.Style.space(4)

    // Canonical group header (NEEDS YOU / RUNNING / RESTING), matching Web & CLI.
    Column {
      visible: rowWrap.sectionTitle !== ""
      width: parent.width
      topPadding: rowWrap.showSectionDivider ? Commons.Style.space(6) : 0
      bottomPadding: Commons.Style.space(2)
      spacing: Commons.Style.space(6)

      PanelSeparator {
        visible: rowWrap.showSectionDivider
        foreground: root.foreground
        strength: 0.08
      }

      RowLayout {
        width: parent.width
        spacing: Commons.Style.space(8)

        PanelSectionHeader {
          Layout.fillWidth: true
          text: rowWrap.sectionTitle
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        MarkReadLink {
          visible: rowWrap.showMarkRead
        }
      }
    }

    CursorSurface {
      id: surface
      width: parent.width
      hasCursor: rowWrap.isSelected
      foreground: root.foreground
      implicitHeight: rowContent.implicitHeight + Commons.Style.space(12)

      MouseArea {
        id: rowHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: {
          root.cursorActive = true
          root.selectedIndex = rowWrap.rowIndex
        }
        onClicked: {
          if (rowWrap.session) {
            svc.attachSession(rowWrap.session)
            root.close()
          }
        }
      }

      RowLayout {
        id: rowContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Commons.Style.space(8)
        anchors.rightMargin: Commons.Style.space(8)
        spacing: Commons.Style.space(10)

        // Real vector harness emblem with corner status LED pip.
        Item {
          Layout.alignment: Qt.AlignVCenter
          Layout.preferredWidth: Commons.Style.space(28)
          Layout.preferredHeight: Commons.Style.space(28)

          BorderSurface {
            anchors.fill: parent
            radius: Math.max(4, Commons.Style.cornerRadius)
            color: rowWrap.isUrgent
              ? Qt.alpha(root.urgent, 0.12)
              : Qt.alpha(root.foreground, rowWrap.isAsleep && !rowWrap.isUnread ? 0.035 : 0.06)
            borderSpec: Commons.Border.flat(
              rowWrap.isUrgent
                ? Qt.alpha(root.urgent, 0.35)
                : Qt.alpha(root.foreground, rowWrap.isAsleep && !rowWrap.isUnread ? 0.08 : 0.14),
              1
            )

            Image {
              visible: rowWrap.harnessSrc !== ""
              anchors.centerIn: parent
              width: Commons.Style.space(15)
              height: width
              sourceSize: Qt.size(width * 2, height * 2)
              source: rowWrap.harnessSrc
              fillMode: Image.PreserveAspectFit
              smooth: true
              mipmap: true
              opacity: (rowWrap.isAsleep && !rowWrap.isUnread && !rowWrap.showActions) ? 0.55 : 0.94
            }

            Text {
              visible: rowWrap.harnessSrc === ""
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰚩"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.body
              opacity: (rowWrap.isAsleep && !rowWrap.isUnread && !rowWrap.showActions) ? 0.55 : 0.90
            }
          }

          // Corner status LED for active/urgent states (resting IDLE/ASLEEP/UNREAD stay clean).
          Rectangle {
            visible: rowWrap.st.dot
            width: Commons.Style.space(9)
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -Commons.Style.space(2)
            anchors.bottomMargin: -Commons.Style.space(2)
            color: root.popupBg

            Rectangle {
              anchors.centerIn: parent
              width: Commons.Style.space(6)
              height: width
              radius: width / 2
              color: rowWrap.st.color

              SequentialAnimation on opacity {
                running: root.opened && rowWrap.st.pulse
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.30; duration: 750; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.30; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
              }
            }
          }
        }

        // Session title + clean metadata (project, model, context %).
        Column {
          Layout.fillWidth: true
          spacing: Commons.Style.space(2)

          RowLayout {
            width: parent.width
            spacing: Commons.Style.space(6)

            // Crisp accent dot for finished turns not yet reviewed in barad prefs.json.
            Rectangle {
              visible: rowWrap.isUnread
              Layout.alignment: Qt.AlignVCenter
              Layout.preferredWidth: Commons.Style.space(6)
              Layout.preferredHeight: Commons.Style.space(6)
              radius: Commons.Style.space(6) / 2
              color: root.accent
            }

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: rowWrap.session ? rowWrap.session.title : ""
              color: (rowWrap.isAsleep && !rowWrap.isUnread && !rowWrap.showActions)
                ? Qt.alpha(root.foreground, 0.78)
                : root.foreground
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.body
              font.bold: rowWrap.session !== null && (!rowWrap.isAsleep || rowWrap.isUnread)
              elide: Text.ElideRight
            }

            // Crisp inline state pill for active/attention rows (hidden while actions show).
            BorderSurface {
              visible: !rowWrap.showActions && rowWrap.pillText !== ""
              implicitWidth: pillLabel.implicitWidth + Commons.Style.space(10)
              implicitHeight: pillLabel.implicitHeight + Commons.Style.space(3)
              color: Qt.alpha(rowWrap.pillColor, root.isLightPopup ? 0.13 : 0.16)
              borderSpec: Commons.Border.flat(Qt.alpha(rowWrap.pillColor, 0.35), 1)
              radius: Math.max(2, Commons.Style.cornerRadius)

              Text {
                id: pillLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: rowWrap.pillText
                color: rowWrap.pillColor
                font.family: root.fontFamily
                font.pixelSize: Math.max(9, Commons.Style.font.caption - 1)
                font.bold: true
                font.letterSpacing: 0.6
              }
            }

            // Calm timestamp for idle rows (hidden while actions show).
            Text {
              visible: !rowWrap.showActions && rowWrap.pillText === "" && text !== ""
              textFormat: Text.PlainText
              text: rowWrap.session ? Model.formatRelativeTime(rowWrap.session.updatedAt, root.clockNowMs) : ""
              color: root.subtle
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.caption
            }
          }

          RowLayout {
            width: parent.width
            spacing: Commons.Style.space(6)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: {
                if (!rowWrap.session) return ""
                const bits = []
                if (rowWrap.session.projectName) bits.push(rowWrap.session.projectName)
                bits.push(rowWrap.session.model !== "" ? rowWrap.session.model : rowWrap.session.harness)
                if (rowWrap.session.contextPct > 0) bits.push(rowWrap.session.contextPct + "% ctx")
                else if (rowWrap.session.state === "idle") bits.push("idle")
                else if (rowWrap.session.state === "asleep") bits.push("asleep")
                return bits.join(" · ")
              }
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              visible: !rowWrap.showActions && rowWrap.pillText !== "" && text !== ""
              textFormat: Text.PlainText
              text: rowWrap.session ? Model.formatRelativeTime(rowWrap.session.updatedAt, root.clockNowMs) : ""
              color: root.subtle
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.caption
            }
          }
        }

        // Right-edge quick actions using Omarchy Nerd Font glyphs.
        Row {
          visible: rowWrap.showActions
          Layout.alignment: Qt.AlignVCenter
          spacing: Commons.Style.space(2)

          PanelActionButton {
            iconText: "󰞷"
            tooltipText: "Open shell (s)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: {
              svc.openShell(rowWrap.session)
              root.close()
            }
          }

          PanelActionButton {
            iconText: "󰓡"
            tooltipText: "Forward port via barad tunnel (t)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            outlined: rowWrap.isTunnelOpen
            onClicked: root.beginTunnelFor(rowWrap.session)
          }

          PanelActionButton {
            visible: rowWrap.session !== null && (rowWrap.session.canWake || rowWrap.session.canStop)
            iconText: (rowWrap.session && rowWrap.session.canStop) ? "󰏤" : "󰐊"
            tooltipText: (rowWrap.session && rowWrap.session.canStop) ? "Stop workspace VM" : "Wake workspace VM"
            foreground: root.foreground
            hoverColor: (rowWrap.session && rowWrap.session.canStop) ? root.urgent : root.foreground
            fontFamily: root.fontFamily
            enabled: !svc.busy
            onClicked: {
              if (!rowWrap.session) return
              if (rowWrap.session.canStop) svc.stopSession(rowWrap.session)
              else svc.wakeSession(rowWrap.session)
            }
          }

          PanelActionButton {
            iconText: "󰏌"
            tooltipText: "Open in web app (w)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: {
              svc.openWeb(rowWrap.session)
              root.close()
            }
          }
        }
      }
    }

    // Machined inline port-forward bar when `t` or `󰓡` is triggered on this session.
    BorderSurface {
      visible: rowWrap.isTunnelOpen
      width: parent.width
      implicitHeight: tunnelCol.implicitHeight + Commons.Style.space(12)
      color: Qt.alpha(root.accent, root.isLightPopup ? 0.06 : 0.08)
      borderSpec: Commons.Border.controlSpec("focus", root.foreground, root.accent)
      radius: Commons.Style.cornerRadius

      function focusPortInput() {
        if (!visible) return
        Qt.callLater(function() {
          portInput.forceActiveFocus()
          portInput.selectAll()
        })
      }

      Component.onCompleted: focusPortInput()
      onVisibleChanged: focusPortInput()

      Column {
        id: tunnelCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Commons.Style.space(8)
        spacing: Commons.Style.space(4)

        RowLayout {
          width: parent.width
          spacing: Commons.Style.space(7)

          Text {
            textFormat: Text.PlainText
            text: "󰓡"
            color: root.accent
            font.family: root.fontFamily
            font.pixelSize: Commons.Style.font.body
          }

          Text {
            textFormat: Text.PlainText
            text: "Tunnel"
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Commons.Style.font.caption
            font.bold: true
          }

          TextInput {
            id: portInput
            Layout.fillWidth: true
            text: root.tunnelPortDraft
            onTextEdited: root.tunnelPortDraft = text
            color: root.foreground
            selectionColor: Qt.alpha(root.accent, 0.35)
            selectedTextColor: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Commons.Style.font.bodySmall
            Keys.onReturnPressed: root.submitTunnelFor(rowWrap.session, text)
            Keys.onEnterPressed: root.submitTunnelFor(rowWrap.session, text)
            Keys.onEscapePressed: {
              root.tunnelSessionId = ""
              root.tunnelError = ""
              rowWrap.tunnelDismissed()
            }

            Text {
              visible: portInput.text === ""
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "3000 or 8080:5173"
              color: root.subtle
              font.family: root.fontFamily
              font.pixelSize: Commons.Style.font.bodySmall
            }
          }

          PanelActionButton {
            iconText: "󰄬"
            tooltipText: "Start tunnel (Enter)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            outlined: true
            onClicked: root.submitTunnelFor(rowWrap.session, portInput.text)
          }

          PanelActionButton {
            iconText: "✕"
            tooltipText: "Cancel (Esc)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: {
              root.tunnelSessionId = ""
              root.tunnelError = ""
              rowWrap.tunnelDismissed()
            }
          }
        }

        Text {
          visible: root.tunnelError !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.tunnelError
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Commons.Style.font.caption
          wrapMode: Text.WordWrap
        }
      }
    }
  }
}
