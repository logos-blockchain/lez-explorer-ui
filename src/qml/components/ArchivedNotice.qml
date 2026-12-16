import QtQuick
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme

// This app is archived: the explorer is now part of the LEZ App.
RowLayout {
    id: root

    signal openLezAppRequested()

    objectName: "explorerArchivedNotice"
    spacing: Theme.spacing.medium

    LogosNotice {
        Layout.fillWidth: true
        shown: true
        severity: LogosNotice.Warning
        title: qsTr("LEZ Explorer is archived")
        message: qsTr("The explorer is now part of the LEZ App. This app won't get any more updates.")
    }

    LogosButton {
        objectName: "explorerOpenLezAppButton"
        text: qsTr("Open LEZ App")
        variant: LogosButton.Variant.Primary
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.openLezAppRequested()
    }
}
