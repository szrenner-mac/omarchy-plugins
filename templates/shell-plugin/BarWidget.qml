import QtQuick
import qs.Ui

// Copy this directory to plugins/<name>/ and replace change.me.template.
// moduleName must be the manifest id. The shell host injects bar and settings.
BarWidget {
  id: root
  moduleName: "change.me.template"

  readonly property string labelText: String(setting("text", "template"))

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.labelText
    tooltipText: "Template plugin"
    pressable: false
    pressFeedbackButtons: Qt.NoButton
  }
}
