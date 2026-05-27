import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: controller

    property bool mapped: false
    property bool presented: false
    property bool loading: false
    property bool pendingCommit: false
    property int queuedSteps: 0
    property int selectedIndex: -1
    property string initialAddress: ""
    property string targetMonitorName: ""
    property real localCursorX: 24
    property real localCursorY: 24
    property string clientsJson: ""
    property string monitorsJson: ""
    property string cursorJson: ""
    property bool clientsReady: false
    property bool monitorsReady: false
    property bool cursorReady: false
    property var currentMonitors: []

    ListModel { id: windowModel }

    function wrapIndex(index, count) {
        return ((index % count) + count) % count;
    }

    function requestCycle(direction) {
        if (mapped && presented && windowModel.count > 0) {
            selectedIndex = wrapIndex(selectedIndex + direction, windowModel.count);
            return;
        }

        if (loading) {
            queuedSteps += direction;
            return;
        }

        closeTimer.stop();
        mapped = false;
        presented = false;
        loading = true;
        pendingCommit = false;
        queuedSteps = direction;
        initialAddress = Hyprland.activeToplevel ? Hyprland.activeToplevel.address : "";
        clientsReady = false;
        monitorsReady = false;
        cursorReady = false;
        Hyprland.refreshToplevels();
        clientsReader.running = true;
        monitorsReader.running = true;
        cursorReader.running = true;
    }

    function shouldShowClient(client) {
        let appClass = String(client.class || client.initialClass || "");
        let title = String(client.title || "");
        let identity = (appClass + " " + title).toLowerCase();
        if (!client.address || client.mapped === false || (appClass === "" && title === ""))
            return false;
        return identity.indexOf("quickshell") === -1
            && identity.indexOf("qs-master") === -1
            && identity.indexOf("qs-alttab") === -1;
    }

    function chooseMonitor(monitors, cursor) {
        for (let i = 0; i < monitors.length; i++) {
            let monitor = monitors[i];
            if (cursor.x >= monitor.x && cursor.x < monitor.x + monitor.width
                    && cursor.y >= monitor.y && cursor.y < monitor.y + monitor.height) {
                targetMonitorName = monitor.name;
                localCursorX = cursor.x - monitor.x;
                localCursorY = cursor.y - monitor.y;
                return;
            }
        }

        if (Hyprland.focusedMonitor) {
            targetMonitorName = Hyprland.focusedMonitor.name;
        } else if (monitors.length > 0) {
            targetMonitorName = monitors[0].name;
        }
        localCursorX = 24;
        localCursorY = 24;
    }

    function tryPresent() {
        if (!clientsReady || !monitorsReady || !cursorReady)
            return;

        let clients = [];
        let monitors = [];
        let cursor = { "x": 24, "y": 24 };
        try {
            clients = JSON.parse(clientsJson);
            monitors = JSON.parse(monitorsJson);
            cursor = JSON.parse(cursorJson);
        } catch (error) {
            loading = false;
            return;
        }

        let visibleClients = clients.filter(shouldShowClient);
        visibleClients.sort((left, right) => {
            let leftRank = Number.isFinite(left.focusHistoryID) ? left.focusHistoryID : 100000;
            let rightRank = Number.isFinite(right.focusHistoryID) ? right.focusHistoryID : 100000;
            return leftRank - rightRank;
        });

        windowModel.clear();
        for (let i = 0; i < visibleClients.length; i++) {
            let client = visibleClients[i];
            windowModel.append({
                "address": String(client.address || ""),
                "appClass": String(client.class || ""),
                "initialClass": String(client.initialClass || ""),
                "windowTitle": String(client.title || "")
            });
        }

        if (windowModel.count === 0) {
            loading = false;
            return;
        }

        let activeIndex = 0;
        for (let i = 0; i < windowModel.count; i++) {
            if (windowModel.get(i).address === initialAddress) {
                activeIndex = i;
                break;
            }
        }
        selectedIndex = wrapIndex(activeIndex + queuedSteps, windowModel.count);
        currentMonitors = monitors;
        chooseMonitor(monitors, cursor);
        loading = false;
        mapped = true;
        Qt.callLater(() => {
            presented = true;
            if (pendingCommit)
                commit();
        });
    }

    function dismiss() {
        presented = false;
        loading = false;
        pendingCommit = false;
        closeTimer.restart();
    }

    function cancel() {
        pendingCommit = false;
        if (mapped)
            dismiss();
    }

    function commit() {
        if (loading || (mapped && !presented)) {
            pendingCommit = true;
            return;
        }

        if (!mapped || !presented || selectedIndex < 0 || selectedIndex >= windowModel.count)
            return;

        let targetAddress = windowModel.get(selectedIndex).address;
        dismiss();
        Qt.callLater(() => Hyprland.dispatch("focuswindow address:" + targetAddress));
    }

    function updateCursorPosition(rawPosition) {
        if (!presented)
            return;

        try {
            chooseMonitor(currentMonitors, JSON.parse(rawPosition));
        } catch (error) {
        }
    }

    Timer {
        id: closeTimer
        interval: 145
        onTriggered: {
            controller.mapped = false;
            controller.selectedIndex = -1;
            windowModel.clear();
        }
    }

    Timer {
        interval: 45
        repeat: true
        running: controller.presented
        triggeredOnStart: true
        onTriggered: {
            if (!cursorTracker.running)
                cursorTracker.running = true;
        }
    }

    IpcHandler {
        target: "alttab"

        function cycle(): void { controller.requestCycle(1); }
        function cycleBack(): void { controller.requestCycle(-1); }
        function commit(): void { controller.commit(); }
        function cancel(): void { controller.cancel(); }
    }

    Process {
        id: clientsReader
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                controller.clientsJson = this.text;
                controller.clientsReady = true;
                controller.tryPresent();
            }
        }
    }

    Process {
        id: monitorsReader
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                controller.monitorsJson = this.text;
                controller.monitorsReady = true;
                controller.tryPresent();
            }
        }
    }

    Process {
        id: cursorReader
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                controller.cursorJson = this.text;
                controller.cursorReady = true;
                controller.tryPresent();
            }
        }
    }

    Process {
        id: cursorTracker
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: controller.updateCursorPosition(this.text)
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: switcherWindow
                required property var modelData
                screen: modelData

                readonly property int tileWidth: 66
                readonly property int tileHeight: 58
                readonly property int innerSpacing: 6
                readonly property int outerPadding: 12

                visible: controller.mapped && controller.targetMonitorName === modelData.name
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                focusable: true

                WlrLayershell.namespace: "qs-alttab"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                onVisibleChanged: {
                    if (visible)
                        keyGrab.forceActiveFocus();
                }

                anchors {
                    top: true
                    left: true
                }

                implicitWidth: outerPadding * 2 + windowModel.count * tileWidth
                    + Math.max(0, windowModel.count - 1) * innerSpacing
                implicitHeight: outerPadding * 2 + tileHeight

                margins {
                    left: Math.max(10, Math.min(switcherWindow.screen.width - switcherWindow.implicitWidth - 10,
                                                controller.localCursorX + 16))
                    top: controller.localCursorY + switcherWindow.implicitHeight + 20 < switcherWindow.screen.height
                        ? controller.localCursorY + 14
                        : Math.max(10, controller.localCursorY - switcherWindow.implicitHeight - 14)
                }

                mask: Region {}

                FocusScope {
                    id: keyGrab
                    anchors.fill: parent
                    focus: switcherWindow.visible

                    Keys.onPressed: (event) => {
                        if (!controller.presented) {
                            event.accepted = true;
                            return;
                        }

                        if (event.key === Qt.Key_Tab) {
                            controller.requestCycle(event.modifiers & Qt.ShiftModifier ? -1 : 1);
                        } else if (event.key === Qt.Key_Escape) {
                            controller.cancel();
                        }

                        event.accepted = true;
                    }

                    Keys.onReleased: (event) => {
                        if (controller.mapped && (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr))
                            controller.commit();

                        event.accepted = true;
                    }

                    Item {
                        id: glassSurface
                        anchors.fill: parent
                        opacity: controller.presented ? 1.0 : 0.0
                        scale: controller.presented ? 1.0 : 0.965
                        transform: Translate {
                            id: glassOffset
                            y: controller.presented ? 0 : 8

                            Behavior on y {
                                NumberAnimation { duration: 190; easing.type: Easing.OutQuart }
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: 190; easing.type: Easing.OutQuart }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: "#16ffffff"
                            border.width: 1
                            border.color: "#5cffffff"
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 15
                            color: "#08ffffff"
                            border.width: 1
                            border.color: "#20ffffff"
                        }

                        Item {
                            anchors.fill: parent
                            anchors.margins: switcherWindow.outerPadding

                            Rectangle {
                                id: selectionPlate
                                width: switcherWindow.tileWidth
                                height: switcherWindow.tileHeight
                                radius: 11
                                x: controller.selectedIndex >= 0
                                    ? controller.selectedIndex * (switcherWindow.tileWidth + switcherWindow.innerSpacing)
                                    : 0
                                y: 0
                                color: "#3a000000"
                                border.width: 0
                                opacity: controller.selectedIndex >= 0 ? 1.0 : 0.0

                                Behavior on x {
                                    NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
                                }
                                Behavior on opacity {
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }
                            }

                            Row {
                                anchors.fill: parent
                                spacing: switcherWindow.innerSpacing

                                Repeater {
                                    model: windowModel

                                    delegate: Rectangle {
                                        id: appTile
                                        required property int index
                                        required property string appClass
                                        required property string initialClass
                                        required property string windowTitle
                                        readonly property var desktopEntry: DesktopEntries.heuristicLookup(appClass)
                                            || DesktopEntries.heuristicLookup(initialClass)
                                        readonly property string displayName: desktopEntry
                                            ? desktopEntry.name
                                            : (appClass !== "" ? appClass : windowTitle)
                                        readonly property string classIcon: appClass.toLowerCase()
                                        readonly property string initialClassIcon: initialClass.toLowerCase()
                                        readonly property string iconName: desktopEntry && desktopEntry.icon !== ""
                                            ? desktopEntry.icon
                                            : (Quickshell.hasThemeIcon(classIcon) ? classIcon
                                               : (Quickshell.hasThemeIcon(initialClassIcon) ? initialClassIcon : ""))
                                        readonly property bool hasIcon: iconName !== ""
                                        readonly property bool selected: controller.selectedIndex === index

                                        width: switcherWindow.tileWidth
                                        height: switcherWindow.tileHeight
                                        radius: 11
                                        color: "transparent"
                                        scale: selected ? 1.06 : 0.94
                                        opacity: selected ? 1.0 : 0.74
                                        y: selected ? -2 : 2

                                        Behavior on scale {
                                            NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
                                        }
                                        Behavior on opacity {
                                            NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
                                        }
                                        Behavior on y {
                                            NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            anchors.topMargin: 6
                                            anchors.bottomMargin: 5
                                            spacing: 3

                                            Item {
                                                Layout.alignment: Qt.AlignHCenter
                                                Layout.preferredWidth: 30
                                                Layout.preferredHeight: 30

                                                IconImage {
                                                    anchors.centerIn: parent
                                                    width: 28
                                                    height: 28
                                                    visible: appTile.hasIcon
                                                    source: visible ? Quickshell.iconPath(appTile.iconName) : ""
                                                    asynchronous: true
                                                }

                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    width: 28
                                                    height: 28
                                                    visible: !appTile.hasIcon
                                                    radius: 4
                                                    color: "#24ffffff"
                                                    border.width: 1
                                                    border.color: "#50ffffff"

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: appTile.displayName.substring(0, 1).toUpperCase()
                                                        color: "#f2f4ff"
                                                        font.family: "JetBrains Mono"
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignHCenter
                                                horizontalAlignment: Text.AlignHCenter
                                                text: appTile.displayName
                                                color: appTile.selected ? "#f5f7ff" : "#c9cfdf"
                                                elide: Text.ElideRight
                                                font.family: "JetBrains Mono"
                                                font.pixelSize: 9
                                                font.weight: appTile.selected ? Font.DemiBold : Font.Medium
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
