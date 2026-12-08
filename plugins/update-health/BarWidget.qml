import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons as Commons

// Bar widget plus its popup panel. Omarchy treats a bar widget with
// open/close/opened as the summon target (shell.qml isBarWidgetPanelPlugin).
// PopupCard is the panel surface used by first-party bar widgets.
// This file is not executed by the installer or the post-update hook.
BarWidget {
  id: root
  moduleName: "zrenner.update-health"

  property bool panelOpen: false
  property int okCount: 0
  property int warnCount: 0
  property int brokenCount: 0
  property string healthStatus: "unknown"
  property string headline: "no report yet"
  property string excerpt: "No report yet."
  property string reportPath: ""
  property string summaryText: ""

  readonly property bool opened: panelOpen
  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string collector: homeDir + "/.config/omarchy/plugins/zrenner.update-health/bin/update-health"

  function open() {
    panelOpen = true
    refresh()
  }

  function close() {
    panelOpen = false
  }

  function toggle() {
    panelOpen ? close() : open()
  }

  function refresh() {
    statusProc.running = false
    statusProc.running = true
  }

  function applyStatus(raw) {
    var data = {}
    try {
      data = JSON.parse(raw || "{}")
    } catch (e) {
      return
    }
    root.okCount = Number(data.ok) || 0
    root.warnCount = Number(data.warn) || 0
    root.brokenCount = Number(data.broken) || 0
    root.healthStatus = String(data.status || "unknown")
    root.headline = String(data.headline || "no report yet")
    root.excerpt = String(data.excerpt || "")
    root.reportPath = String(data.reportPath || "")
  }

  Component.onCompleted: refresh()

  Process {
    id: statusProc
    command: [root.collector, "status", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
  }

  Process {
    id: summaryProc
    command: [root.collector, "summarize"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.summaryText = String(text || "")
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.headline
    tooltipText: "Update health"
    active: root.brokenCount > 0
    onPressed: root.toggle()
  }

  PopupCard {
    id: card
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.panelOpen
    contentWidth: 440
    contentHeight: 460

    Column {
      width: 408
      spacing: 8

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.body
        text: root.excerpt
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.caption
        text: "Suggestions in the report are not run. Nothing is disabled, and sudo is not used."
      }

      Button {
        text: "Open full report"
        onClicked: {
          if (root.reportPath !== "" && root.bar)
            root.bar.run("xdg-open " + Commons.Util.shellQuote(root.reportPath))
        }
      }

      Button {
        text: "Summarize with Grok"
        onClicked: {
          root.summaryText = ""
          summaryProc.running = false
          summaryProc.running = true
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: root.summaryText !== ""
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.body
        text: root.summaryText
      }
    }
  }
}
