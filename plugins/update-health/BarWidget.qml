import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons as Commons

// Compact bar mark plus a scrolling report card.
// Omarchy summons a bar widget that implements open/close/opened.
// PopupCard is the bordered panel first-party widgets use.
// This file is not executed by the installer or the post-update hook.
BarWidget {
  id: root
  moduleName: "zrenner.update-health"

  property bool panelOpen: false
  property int okCount: 0
  property int warnCount: 0
  property int brokenCount: 0
  property int badgeCount: 0
  property string healthStatus: "unknown"
  property string tooltipText: "Update health"
  property string versionsText: ""
  property string attentionText: "No report yet."
  property string excerpt: "No report yet."
  property string reportPath: ""
  property string summaryText: ""

  // Font Awesome heartbeat, in the nerd-font private-use range the bar icons use.
  readonly property string healthGlyph: "\uf21e"
  readonly property bool opened: panelOpen
  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string collector: homeDir + "/.config/omarchy/plugins/zrenner.update-health/bin/update-health"
  readonly property color tone: {
    if (brokenCount > 0)
      return (bar && bar.urgent) ? bar.urgent : Commons.Color.urgent
    if (warnCount > 0)
      return Commons.Color.warning
    return (bar && bar.barForeground) ? bar.barForeground : Commons.Color.foreground
  }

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

  function linesOf(value) {
    if (!value || !value.length)
      return ""
    return value.join("\n")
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
    root.badgeCount = Number(data.count) || 0
    root.healthStatus = String(data.status || "unknown")
    root.tooltipText = String(data.tooltip || "Update health")
    root.versionsText = root.linesOf(data.versions)
    root.attentionText = root.linesOf(data.attention)
    if (root.attentionText === "")
      root.attentionText = "Nothing in warn or broken."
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

  implicitWidth: mark.implicitWidth
  implicitHeight: mark.implicitHeight

  Row {
    id: mark
    spacing: 2

    WidgetButton {
      id: button
      bar: root.bar
      text: root.healthGlyph
      foreground: root.tone
      useActiveColor: false
      tooltipText: root.tooltipText
      onPressed: root.toggle()
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.badgeCount > 0
      text: String(root.badgeCount)
      color: root.tone
      font.family: root.bar ? root.bar.fontFamily : Commons.Style.font.family
      font.pixelSize: Commons.Style.font.caption
      renderType: Text.NativeRendering
    }
  }

  PopupCard {
    id: card
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.panelOpen
    contentWidth: 440
    readonly property int screenCap: Math.max(240, Math.round((screenH > 0 ? screenH : 900) * 0.7))
    contentHeight: Math.min(screenCap, Math.max(240, reportBody.implicitHeight + actions.implicitHeight + verticalContentInset + 16))

    Item {
      id: frame
      anchors.fill: parent

      Flickable {
        id: scroller
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: actions.top
        anchors.bottomMargin: 8
        clip: true
        contentWidth: width
        contentHeight: reportBody.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ScrollBar.vertical: ScrollBar {
          policy: ScrollBar.AsNeeded
        }

        Column {
          id: reportBody
          width: scroller.width
          spacing: 8

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: root.tone
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.subtitle
            text: root.healthStatus
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            text: "ok " + root.okCount + "   warn " + root.warnCount + "   broken " + root.brokenCount
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            text: root.versionsText
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.subtitle
            text: "Needs attention"
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            text: root.attentionText
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.subtitle
            text: "Full report"
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            text: root.excerpt
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            visible: root.summaryText !== ""
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            text: root.summaryText
          }
        }
      }

      Column {
        id: actions
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: 6

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          color: Commons.Color.popups.text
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
      }
    }
  }
}
