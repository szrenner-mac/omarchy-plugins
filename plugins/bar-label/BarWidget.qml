import QtQuick
import qs.Ui

// Bar widget for omarchy-shell. The host injects `bar` and `settings`.
// `setting()` is defined on BarWidget in shell/Ui/BarWidget.qml.
// This file is not executed by the collection installer.
BarWidget {
  id: root
  moduleName: "zrenner.bar-label"

  readonly property string labelText: String(setting("text", "label"))

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.labelText
    tooltipText: String(root.setting("tooltip", "Bar label"))
    // A label is read, not pressed. WidgetButton documents the same for the clock.
    pressable: false
    pressFeedbackButtons: Qt.NoButton
  }
}
