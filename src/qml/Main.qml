import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme
import "components"

Rectangle {
    id: root
    color: Theme.palette.background

    // Typed replica of the backend; non-null once the plugin is registered,
    // `ready` tracks the live connection.
    readonly property var backend: logos.module("lez_explorer_ui")
    property bool ready: false

    // Self-managed navigation history (browser-style back/forward). Each entry
    // is a descriptor { type, param?, query? }.
    property var history: []
    property int histIndex: -1

    // --- Navigation API (pages call these via the injected `explorer`) ---
    function sameDescriptor(a, b) {
        if (!a || !b)
            return false;
        if (a.type !== b.type)
            return false;
        if (a.type === "home")
            return true;
        if (a.type === "search")
            return a.query === b.query;
        return a.param === b.param;
    }
    function navigateTo(desc) {
        // Navigating to the page we're already on is a no-op — don't grow the
        // history (so e.g. Home-while-home doesn't wake the Back button).
        var current = root.histIndex >= 0 ? root.history[root.histIndex] : null;
        if (root.sameDescriptor(current, desc))
            return;
        var h = root.history.slice(0, root.histIndex + 1);
        h.push(desc);
        root.history = h;
        root.histIndex = h.length - 1;
        root.render();
    }
    function navigateBlock(id) { root.navigateTo({ type: "block", param: id }); }
    function navigateTx(hash) { root.navigateTo({ type: "tx", param: hash }); }
    function navigateAccount(id) { root.navigateTo({ type: "account", param: id }); }
    function navigateSettings() { root.navigateTo({ type: "settings" }); }
    function showSearchResults(results, query) {
        root.navigateTo({ type: "search", param: results, query: query });
    }
    function goHome() { root.navigateTo({ type: "home" }); }
    function goBack() { if (root.histIndex > 0) { root.histIndex--; root.render(); } }
    function goForward() { if (root.histIndex < root.history.length - 1) { root.histIndex++; root.render(); } }

    function render() {
        if (root.histIndex < 0)
            return;
        var d = root.history[root.histIndex];
        var props = { explorer: root };
        var url = "pages/HomePage.qml";
        if (d.type === "block") {
            url = "pages/BlockPage.qml";
            props.blockId = d.param;
        } else if (d.type === "tx") {
            url = "pages/TransactionPage.qml";
            props.txHash = d.param;
        } else if (d.type === "account") {
            url = "pages/AccountPage.qml";
            props.accountId = d.param;
        } else if (d.type === "search") {
            url = "pages/SearchResultsPage.qml";
            props.results = d.param;
            props.query = d.query || "";
        } else if (d.type === "settings") {
            url = "pages/SettingsPage.qml";
        }
        pageLoader.setSource(Qt.resolvedUrl(url), props);
        navBar.canGoBack = root.histIndex > 0;
        navBar.canGoForward = root.histIndex < root.history.length - 1;
    }

    Connections {
        target: logos
        function onViewModuleReadyChanged(moduleName, isReady) {
            if (moduleName === "lez_explorer_ui")
                root.ready = isReady && root.backend !== null;
        }
    }
    Component.onCompleted: {
        root.ready = root.backend !== null && logos.isViewModuleReady("lez_explorer_ui");
        root.goHome();
    }

    readonly property var syncStatus: root.backend ? root.backend.syncStatus : null
    readonly property string syncError: (syncStatus && syncStatus.error) ? syncStatus.error : ""
    readonly property string syncState: (syncStatus && syncStatus.state) ? syncStatus.state : ""
    readonly property bool errorLooksUnreachable: {
        var e = root.syncError.toLowerCase();
        if (e === "")
            return false;
        return e.indexOf("error sending request") >= 0
            || e.indexOf("connection refused") >= 0
            || e.indexOf("cannot reach") >= 0
            || e.indexOf("tcp connect error") >= 0
            || e.indexOf("operation timed out") >= 0;
    }

    readonly property bool nodeUnreachable:
        root.errorLooksUnreachable
        && root.syncState !== "Syncing"
        && root.syncState !== "CaughtUp"

    // Raise another app: the Blockchain app manages the node, the LEZ App replaces this one.
    function openApp(name) {
        if (typeof logos === "undefined" || typeof logos.request !== "function")
            return;
        logos.request("basecamp.apps.launch", { app: name }, function (res) {});
    }

    ArchivedNotice {
        id: archivedNotice
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Theme.spacing.large
        onOpenLezAppRequested: root.openApp("lez_wallet_ui")
    }

    ColumnLayout {
        anchors.top: archivedNotice.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Theme.spacing.large
        anchors.topMargin: Theme.spacing.medium
        spacing: Theme.spacing.medium

        NavigationBar {
            id: navBar
            Layout.fillWidth: true
            onBackClicked: root.goBack()
            onForwardClicked: root.goForward()
            onHomeClicked: root.goHome()
            onSettingsClicked: root.navigateSettings()
        }

        SequencerStatusBar {
            syncState: root.syncState
            syncError: root.syncError
            chainHeight: root.backend ? root.backend.chainHeight : 0
            replayedSlot: root.syncStatus && root.syncStatus.replayedSlot ? root.syncStatus.replayedSlot : 0
            targetSlot: root.syncStatus && root.syncStatus.targetSlot ? root.syncStatus.targetSlot : 0
            nodeUnreachable: root.nodeUnreachable
            onOpenBlockchainAppRequested: root.openApp("blockchain_ui")
        }

        SearchBar {
            Layout.fillWidth: true
            // Only searchable once the sequencer is actually answering.
            enabled: root.backend && root.backend.connectionStatus === "Connected"
            onSearchRequested: function (query) {
                if (!root.backend || query.trim().length === 0)
                    return;
                logos.watch(root.backend.search(query), function (results) {
                    var blocks = results && results.blocks ? results.blocks : [];
                    var txs = results && results.transactions ? results.transactions : [];
                    var accts = results && results.accounts ? results.accounts : [];
                    var total = blocks.length + txs.length + accts.length;
                    if (total === 1) {
                        if (blocks.length === 1)
                            root.navigateBlock(blocks[0].blockId);
                        else if (txs.length === 1)
                            root.navigateTx(txs[0].hash);
                        else
                            root.navigateAccount(accts[0].accountId);
                    } else {
                        root.showSearchResults(results, query);
                    }
                }, function (err) {
                    root.showSearchResults({ blocks: [], transactions: [], accounts: [] }, query);
                });
            }
        }

        Loader {
            id: pageLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    // Readiness overlay — covers the view below the archived notice until the backend connects.
    Rectangle {
        anchors.top: archivedNotice.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: !root.ready
        color: Theme.palette.background

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Theme.spacing.medium

            BusyIndicator {
                running: !root.ready
                Layout.alignment: Qt.AlignHCenter
            }
            LogosText {
                text: "Connecting to sequencer backend…"
                color: Theme.palette.textSecondary
                font.pixelSize: Theme.typography.secondaryText
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }
}
