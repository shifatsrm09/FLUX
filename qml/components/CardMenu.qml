import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme

// Right-click menu for a file / folder card:
// In Library: Open | Bookmark | Copy | Paste (if folder) | Rename | Delete | Show in folder
// Outside Library (Search/Online): Open | Bookmark | Download
Menu {
    id: menu

    property bool isFolder: false
    property bool bookmarked: false
    property bool canRemoveFromHistory: false
    property bool canBookmark: true
    property bool canDownload: true
    property bool canShowInFolder: false
    property bool isLibraryItem: false
    property string itemPath
    property string fileSize
    property string sizeLabel
    property int sizeRequest: 0
    onAboutToShow: {
        if (!isLibraryItem) return
        sizeLabel = fileSize
        if (!sizeLabel && itemPath && fluxDownloads)
            sizeRequest = fluxDownloads.requestPathSize(itemPath)
    }
    onClosed: sizeRequest = 0
    Connections {
        target: menu.sizeRequest ? fluxDownloads : null
        function onPathSizeReady(request, size) {
            if (request !== menu.sizeRequest) return
            menu.sizeLabel = size
            menu.sizeRequest = 0
        }
    }

    property bool canPaste: false

    signal openRequested()
    signal removeFromHistoryRequested()
    signal bookmarkToggled()
    signal downloadRequested()
    signal showInFolderRequested()
    signal copyRequested()
    signal pasteRequested()
    signal renameRequested()
    signal deleteRequested()

    width: canRemoveFromHistory ? 284 : 222
    padding: 0
    spacing: 0
    margins: 8
    modal: false
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle { color: "#F5121212" }

    component Entry: MenuItem {
        id: entry
        readonly property bool activeRow: enabled && (highlighted || hovered || visualFocus)
        implicitHeight: visible ? 46 : 0
        height: implicitHeight
        leftPadding: 14
        rightPadding: 16
        hoverEnabled: true

        contentItem: Text {
            text: entry.text
            font.family: Theme.fontFamily
            font.pixelSize: 15
            font.weight: entry.down ? Font.DemiBold : Font.Normal
            color: !entry.enabled ? Theme.textMute : entry.activeRow || entry.down ? "#FFFFFF" : "#CCCCCC"
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideMiddle
        }

        background: Rectangle {
            color: entry.down ? "#252525" : entry.activeRow ? "#1D1D1D" : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
    }

    Entry {
        text: "Open"
        onTriggered: menu.openRequested()
    }

    Entry {
        visible: menu.canBookmark
        text: menu.bookmarked ? "Remove bookmark" : "Bookmark"
        onTriggered: menu.bookmarkToggled()
    }

    Entry {
        visible: menu.canRemoveFromHistory
        text: "Remove from Continue Watching"
        onTriggered: menu.removeFromHistoryRequested()
    }

    Entry {
        visible: menu.isLibraryItem
        text: "Copy"
        onTriggered: menu.copyRequested()
    }

    Entry {
        visible: menu.isLibraryItem && menu.isFolder
        text: "Paste"
        enabled: menu.canPaste
        onTriggered: menu.pasteRequested()
    }

    Entry {
        visible: menu.isLibraryItem
        text: "Rename"
        onTriggered: menu.renameRequested()
    }

    Entry {
        visible: menu.isLibraryItem
        text: "Delete"
        onTriggered: menu.deleteRequested()
    }

    Entry {
        visible: menu.canShowInFolder
        text: "Show in folder"
        onTriggered: menu.showInFolderRequested()
    }

    Entry {
        visible: menu.canDownload
        text: menu.isFolder ? "Download folder" : "Download"
        enabled: menu.canDownload
        onTriggered: menu.downloadRequested()
    }

    Entry {
        visible: menu.isLibraryItem
        enabled: false
        text: menu.sizeRequest ? "Calculating size…" : menu.sizeLabel ? "Size  " + menu.sizeLabel : "Size unavailable"
    }
}
