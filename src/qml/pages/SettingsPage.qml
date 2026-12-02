import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Logos.Controls
import Logos.Theme
import "../components"

Item {
    id: page

    property var explorer
    readonly property var backend: explorer ? explorer.backend : null
    property bool statusIsError: false
    // Armed by the first "Delete Cache" tap; a second tap actually wipes.
    property bool confirmingReset: false
    // True once the raw JSON was edited or reset to the default, making it the base that Save merges the form fields into.
    property bool jsonDirty: false
    property bool advancedOpen: false
    property bool seedingEditor: false

    Component.onCompleted: {
        if (!page.backend)
            return;
        var base = (page.backend.configText && page.backend.configText.length > 0)
                 ? page.backend.configText : page.backend.defaultConfig;
        page.populateFrom(base);
        page.seedEditor(base);
    }

    // Surface backend-side failures (write/start) in the status line.
    Connections {
        target: page.backend
        ignoreUnknownSignals: true
        function onError(message) {
            page.setStatus(message, true);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.spacing.medium

        SectionHeader { title: "Sequencer Settings" }

        LogosText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: "The sequencer starts automatically with these settings. Change a field "
                  + "and press Save to persist the config and restart the sequencer."
            color: Theme.palette.textSecondary
            font.pixelSize: Theme.typography.secondaryText
        }

        FormField {
            id: nodeUrlField
            Layout.fillWidth: true
            label: "Bedrock Node URL"
            placeholder: "http://localhost:8080"
            errorText: text.trim() === "" || /^https?:\/\/.+/.test(text.trim())
                       ? "" : "Must start with http:// or https://"
        }

        FormField {
            id: channelField
            Layout.fillWidth: true
            label: "Channel ID"
            mono: true
            placeholder: "64 hex characters"
            errorText: text.trim() === "" || /^[0-9a-fA-F]{64}$/.test(text.trim())
                       ? "" : "Must be exactly 64 hex characters"
        }

        // Advanced ▸ raw JSON, collapsed by default, for config keys the form doesn't edit, such as `bedrock_config.auth`.
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            LogosText {
                text: (page.advancedOpen ? "▾ " : "▸ ") + "Advanced: raw config JSON"
                color: Theme.palette.textSecondary
                font.pixelSize: Theme.typography.secondaryText
            }
            TapHandler { onTapped: page.advancedOpen = !page.advancedOpen }
        }

        Rectangle {
            visible: page.advancedOpen
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.spacing.radiusLarge
            color: Theme.palette.backgroundElevated
            border.width: 1
            border.color: editor.activeFocus ? Theme.palette.borderInteractive
                                             : Theme.palette.borderSecondary
            clip: true

            TextArea {
                id: editor
                anchors.fill: parent
                anchors.margins: Theme.spacing.medium
                font.family: "Menlo, Monaco, Courier New, monospace"
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.text
                wrapMode: TextArea.Wrap
                background: Item {}
                onTextChanged: if (!page.seedingEditor) page.jsonDirty = true
            }
        }

        // Filler so the buttons stay at the bottom while Advanced is collapsed.
        Item {
            visible: !page.advancedOpen
            Layout.fillHeight: true
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.medium

            LogosText {
                id: statusLabel
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: page.statusIsError ? Theme.palette.error : Theme.palette.success
                font.pixelSize: Theme.typography.secondaryText
            }

            // Delete the sequencer's RocksDB cache and re-sync (two-tap confirm).
            Rectangle {
                Layout.preferredHeight: 38
                Layout.preferredWidth: 150
                radius: Theme.spacing.radiusMedium
                color: resetCacheHover.hovered ? Qt.lighter(Theme.palette.error, 1.1) : Theme.palette.error

                HoverHandler { id: resetCacheHover }
                TapHandler { onTapped: page.resetCache() }

                LogosText {
                    anchors.centerIn: parent
                    text: page.confirmingReset ? "Confirm delete" : "Delete Cache"
                    color: Theme.palette.background
                    font.pixelSize: Theme.typography.secondaryText
                    font.weight: Theme.typography.weightBold
                }
            }

            // Reset form + JSON to the built-in template.
            Rectangle {
                Layout.preferredHeight: 38
                Layout.preferredWidth: 150
                radius: Theme.spacing.radiusMedium
                color: resetHover.hovered ? Theme.palette.backgroundSecondary : Theme.palette.backgroundElevated
                border.width: 1
                border.color: Theme.palette.borderSecondary

                HoverHandler { id: resetHover }
                TapHandler { onTapped: page.resetToDefault() }

                LogosText {
                    anchors.centerIn: parent
                    text: "Reset to default"
                    color: Theme.palette.textSecondary
                    font.pixelSize: Theme.typography.secondaryText
                }
            }

            // Save + (re)start.
            Rectangle {
                Layout.preferredHeight: 38
                Layout.preferredWidth: 150
                radius: Theme.spacing.radiusMedium
                color: saveHover.hovered ? Qt.lighter(Theme.palette.primary, 1.1) : Theme.palette.primary

                HoverHandler { id: saveHover }
                TapHandler { onTapped: page.save() }

                LogosText {
                    anchors.centerIn: parent
                    text: "Save & Start"
                    color: Theme.palette.background
                    font.pixelSize: Theme.typography.secondaryText
                    font.weight: Theme.typography.weightBold
                }
            }
        }
    }

    function setStatus(message, isError) {
        page.statusIsError = isError;
        statusLabel.text = message;
    }

    // Set editor text without tripping the user-edit dirty flag.
    function seedEditor(text) {
        page.seedingEditor = true;
        editor.text = text;
        page.seedingEditor = false;
        page.jsonDirty = false;
    }

    // Fill the form fields from a config JSON string (missing keys => empty).
    function populateFrom(json) {
        var obj = {};
        try { obj = JSON.parse(json); } catch (e) { obj = {}; }
        var bedrock = obj.bedrock_config || {};
        nodeUrlField.text = bedrock.node_url || "";
        channelField.text = bedrock.channel_id || "";
    }

    // "" when all form fields are valid, else the first problem.
    function validateFields() {
        if (!/^https?:\/\/.+/.test(nodeUrlField.text.trim()))
            return "Bedrock node URL must start with http:// or https://.";
        if (!/^[0-9a-fA-F]{64}$/.test(channelField.text.trim()))
            return "Channel ID must be exactly 64 hex characters.";
        return "";
    }

    function resetToDefault() {
        if (!page.backend)
            return;
        page.confirmingReset = false;
        page.populateFrom(page.backend.defaultConfig);
        page.seedEditor(page.backend.defaultConfig);
        // Save then builds on the default rather than on the saved config.
        page.jsonDirty = true;
        page.setStatus("", false);
    }

    // Delete the sequencer's RocksDB cache and re-sync. First tap arms; a second
    // tap confirms (it's destructive — wipes the local index).
    function resetCache() {
        if (!page.backend)
            return;
        // Nothing to reset to until a config has been saved; don't arm the
        // destructive confirm — point the user at Save first.
        if (!page.backend.configText || page.backend.configText.length === 0) {
            page.confirmingReset = false;
            page.setStatus("Save a sequencer config first, then you can delete the cache.", true);
            return;
        }
        if (!page.confirmingReset) {
            page.confirmingReset = true;
            page.setStatus("Click “Confirm delete” to wipe the local index and re-sync from scratch.", true);
            return;
        }
        page.confirmingReset = false;
        page.setStatus("Deleting cache…", false);
        logos.watch(page.backend.resetSequencerCache(),
            function (ok) {
                if (ok) {
                    page.setStatus("Cache deleted. Sequencer restarting…", false);
                    page.explorer.goHome();
                }
                // On failure the backend emits error() (shown by onError above).
            },
            function (err) {
                page.setStatus("Error: " + err, true);
            });
    }

    // Merges the form's fields into the base JSON (the edited raw JSON if dirty, else the saved config), keeping its other keys, and saves and starts it.
    function save() {
        if (!page.backend)
            return;
        // A save cancels a pending cache-delete confirmation.
        page.confirmingReset = false;

        var problem = page.validateFields();
        if (problem !== "") {
            page.setStatus(problem, true);
            return;
        }

        var base = page.jsonDirty ? editor.text
                 : ((page.backend.configText && page.backend.configText.length > 0)
                    ? page.backend.configText : page.backend.defaultConfig);
        var obj;
        try {
            obj = JSON.parse(base);
        } catch (e) {
            page.setStatus("Invalid JSON in the advanced editor: " + e, true);
            return;
        }
        if (typeof obj !== "object" || obj === null || Array.isArray(obj)) {
            page.setStatus("Config must be a JSON object.", true);
            return;
        }

        if (typeof obj.bedrock_config !== "object" || obj.bedrock_config === null || Array.isArray(obj.bedrock_config))
            obj.bedrock_config = {};
        obj.bedrock_config.node_url = nodeUrlField.text.trim();
        obj.bedrock_config.channel_id = channelField.text.trim().toLowerCase();

        var out = JSON.stringify(obj, null, 4);

        // An unchanged config, compared as JSON rather than as text, doesn't restart a sequencer that is starting or running.
        var sync = page.backend.syncStatus;
        var running = !!sync && ["Starting", "Syncing", "CaughtUp"].indexOf(sync.state) >= 0;
        var current = page.backend.configText;
        if (running && current && current.length > 0) {
            try {
                if (JSON.stringify(JSON.parse(current)) === JSON.stringify(obj)) {
                    page.seedEditor(out);
                    page.setStatus("", false);
                    page.explorer.goHome();
                    return;
                }
            } catch (e) {
                // Unparseable stored config — treat as changed and save normally.
            }
        }

        page.setStatus("Saving…", false);
        logos.watch(page.backend.applyConfigJson(out),
            function (ok) {
                if (ok) {
                    page.seedEditor(out);
                    page.setStatus("Saved. Sequencer starting…", false);
                    page.explorer.goHome();
                }
                // On failure the backend emits error() with a specific reason
                // (shown by onError above) — don't clobber it with a generic line.
            },
            function (err) {
                page.setStatus("Error: " + err, true);
            });
    }
}
