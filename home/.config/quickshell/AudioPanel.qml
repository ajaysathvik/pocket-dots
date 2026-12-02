// AudioPanel.qml — volume, input/output device dropdowns, and per-app mixer
// unfolded FROM the notch (Control Centre > Volume).
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    readonly property bool active: ShellState.panel === "audio"

    onActiveChanged: {
        if (root.active) {
            keys.forceActiveFocus();
        } else {
            ShellState.audioInputOpen = false;
            ShellState.audioOutputOpen = false;
        }
    }

    function nodesOf(sink) {
        const vs = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < vs.length; i++) {
            const n = vs[i];
            if (n.isStream || !n.audio) continue;
            if (!n.isSink && String(n.name || "").indexOf(".monitor") >= 0) continue;
            if (n.isSink === sink) out.push(n);
        }
        return out;
    }

    function playbackStreams() {
        const vs = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < vs.length; i++) {
            const n = vs[i];
            if (!n.isStream || !n.audio) continue;
            if ((n.type & PwNodeType.AudioOutStream) !== PwNodeType.AudioOutStream) continue;
            const app = n.properties ? String(n.properties["application.name"] || "") : "";
            const nname = String(n.name || "").toLowerCase();
            if (app.toLowerCase() === "quickshell" || nname.indexOf("quickshell") === 0) continue;
            out.push(n);
        }
        return out;
    }

    readonly property var sinks: nodesOf(true)
    readonly property var sources: nodesOf(false)
    readonly property var streams: playbackStreams()

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool micMuted: (source && source.audio) ? source.audio.muted : true
    readonly property bool allStreamsMuted: {
        if (root.streams.length === 0) return false;
        for (let i = 0; i < root.streams.length; i++) {
            const s = root.streams[i];
            if (s.audio && !s.audio.muted) return false;
        }
        return true;
    }

    PwObjectTracker {
        objects: {
            const list = [];
            if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink);
            if (Pipewire.defaultAudioSource) list.push(Pipewire.defaultAudioSource);
            return list.concat(root.sinks, root.sources, root.streams);
        }
    }

    PwNodePeakMonitor {
        id: sourcePeak
        node: root.source || null
        enabled: root.active && !!root.source && !root.micMuted
    }

    readonly property string commonPrefix: {
        const all = root.sinks.concat(root.sources).map(function (n) {
            return String(n && n.description ? n.description : "");
        });
        if (all.length < 2) return "";
        let p = all[0];
        for (let i = 1; i < all.length; i++) {
            let j = 0;
            while (j < p.length && j < all[i].length && p[j] === all[i][j]) j++;
            p = p.slice(0, j);
            if (p.length === 0) break;
        }
        return p;
    }

    function fullName(n) {
        if (!n) return "";
        return String(n.description || n.nickname || n.name || "");
    }

    function translateTerms(s) {
        return s
            .replace(/HDMI \/ DisplayPort (\d+) Output/i, "HDMI $1")
            .replace(/\bDigital Microphone\b/i, I18n.tr("Micrófono digital"))
            .replace(/\bStereo Microphone\b/i, I18n.tr("Micrófono estéreo"))
            .replace(/\bInternal Microphone\b/i, I18n.tr("Micrófono interno"))
            .replace(/\bMicrophone\b/i, I18n.tr("Micrófono"))
            .replace(/\bSpeakers?\b/i, I18n.tr("Altavoces"))
            .replace(/\bHeadphones\b/i, I18n.tr("Auriculares"))
            .replace(/\bHeadset\b/i, I18n.tr("Auriculares"))
            .replace(/\bBuilt-?in\b/i, I18n.tr("Integrado"))
            .replace(/\s+(Output|Input)\b/i, "")
            .trim();
    }

    function shortName(n, fallback) {
        if (!n) return fallback || "";
        const nick = String(n.nickname || "").trim();
        let s = "";
        if (nick.length > 0 && nick.length <= 28) {
            s = nick;
        } else {
            const full = root.fullName(n);
            s = (root.commonPrefix.length > 0 && full.indexOf(root.commonPrefix) === 0)
                ? full.slice(root.commonPrefix.length) : full;
            s = s.replace(/^[\s\-–·:,()]+/, "");
        }
        return root.translateTerms(s.length > 0 ? s : root.fullName(n));
    }

    function deviceIcon(n, isSink) {
        if (!isSink) return (n && n.audio && n.audio.muted) ? Icons.micOff : Icons.mic;
        const text = (root.fullName(n) + " " + String(n && n.name ? n.name : "")).toLowerCase();
        if (/headphone|headset|earbud|airpods|buds|bluez/.test(text)) return Icons.headphones;
        return Icons.speaker;
    }

    function streamName(n) {
        if (!n) return "";
        const props = n.properties || {};
        const app = String(props["application.name"] || "").trim();
        const media = String(props["media.name"] || "").trim();
        if (app.length > 0 && media.length > 0 && media.toLowerCase() !== app.toLowerCase()
                && media.toLowerCase().indexOf("playback") < 0) {
            return app + " · " + media;
        }
        return app || String(n.description || n.nickname || n.name || I18n.tr("Aplicación"));
    }

    function streamIconPath(n) {
        if (!n) return "";
        const props = n.properties || {};
        const iconProp = String(props["application.icon-name"] || "").trim();
        const binProp = String(props["application.process.binary"] || "").trim();
        const appName = String(props["application.name"] || "").trim();
        let iconName = iconProp;
        if (iconName.length === 0 && binProp.length > 0) iconName = ShellState.iconForClass(binProp);
        if (iconName.length === 0 && appName.length > 0) iconName = ShellState.iconForClass(appName);
        if (iconName.length === 0) return "";
        return Quickshell.iconPath(iconName, "");
    }

    function toggleMicMute() {
        if (root.source && root.source.audio) {
            root.source.audio.muted = !root.source.audio.muted;
        }
    }

    function toggleAllStreamsMute() {
        const target = !root.allStreamsMuted;
        for (let i = 0; i < root.streams.length; i++) {
            const s = root.streams[i];
            if (s.audio) s.audio.muted = target;
        }
    }

    // swallows clicks so empty space doesn't dismiss the notch
    MouseArea {
        anchors.fill: parent
        onClicked: { ShellState.audioInputOpen = false; ShellState.audioOutputOpen = false; }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: function (e) {
            if (ShellState.audioInputOpen || ShellState.audioOutputOpen) {
                ShellState.audioInputOpen = false;
                ShellState.audioOutputOpen = false;
            } else {
                ShellState.closePanel();
            }
            e.accepted = true;
        }
    }

    component PillSwitch: Rectangle {
        id: sw
        property bool checked: false
        property bool enabled: true
        property color activeColor: Colors.accent
        signal toggled()

        implicitWidth: 40
        implicitHeight: 22
        radius: 11
        opacity: sw.enabled ? 1 : 0.4
        color: sw.checked ? sw.activeColor : Colors.fill1
        Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

        Rectangle {
            width: 16; height: 16; radius: 8
            color: "#ffffff"
            y: 3
            x: sw.checked ? parent.width - width - 3 : 3
            Behavior on x { NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }
    }

    component PeakBars: Row {
        id: pb
        property real level: 0
        property bool active: true
        property color barColor: Colors.accent
        property int count: 8
        spacing: 2

        Repeater {
            model: pb.count
            Rectangle {
                required property int index
                readonly property real threshold: (index + 0.5) / pb.count
                readonly property real env: Math.sin(((index + 0.5) / pb.count) * Math.PI)
                readonly property real amp: pb.active ? Math.max(0.18, Math.min(1, pb.level * 1.35 * (0.65 + 0.6 * env))) : 0.18
                readonly property bool lit: pb.active && pb.level >= threshold * 0.55

                width: 2.5
                height: Math.round(4 + 12 * amp)
                radius: 1.25
                anchors.verticalCenter: parent.verticalCenter
                color: lit ? pb.barColor : Colors.fill1
                Behavior on height { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
                Behavior on color { ColorAnimation { duration: 90 } }
            }
        }
    }

    component DevicePicker: ColumnLayout {
        id: dp
        property bool isSink: true
        property var devices: []
        property var currentDevice: null
        property string emptyLabel: ""
        property bool open: false
        signal toggleOpen()
        signal picked(var dev)

        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            id: pill
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: Appearance.radS
            color: dp.open ? Colors.fill2 : (pillMa.containsMouse ? Colors.fill2 : Colors.fill3)
            border.width: 1
            border.color: dp.open ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.45) : Colors.hairline
            Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }
            Behavior on border.color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 10

                Text {
                    text: root.deviceIcon(dp.currentDevice, dp.isSink)
                    color: dp.currentDevice ? Colors.accentInk : Colors.label3
                    font.family: Appearance.font; font.pixelSize: Appearance.fsM
                }
                Text {
                    Layout.fillWidth: true
                    text: root.shortName(dp.currentDevice, dp.emptyLabel)
                    color: dp.currentDevice ? Colors.label : Colors.label3
                    elide: Text.ElideRight
                    font.family: Appearance.fontUI; font.pixelSize: Appearance.fsS
                    font.weight: Appearance.wMedium
                }
                Text {
                    text: dp.open ? Icons.chevronUp : Icons.chevronDown
                    color: pillMa.containsMouse || dp.open ? Colors.label : Colors.label3
                    font.family: Appearance.font; font.pixelSize: Appearance.fsM
                }
            }

            MouseArea {
                id: pillMa
                anchors.fill: parent
                hoverEnabled: true
                enabled: dp.devices.length > 0
                cursorShape: dp.devices.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: dp.toggleOpen()
            }
        }

        // Inline expanding dropdown menu
        Rectangle {
            id: menuBox
            Layout.fillWidth: true
            readonly property int targetH: dp.open && dp.devices.length > 0 ? (menuCol.implicitHeight + 8) : 0
            Layout.preferredHeight: targetH
            visible: Layout.preferredHeight > 1
            clip: true
            radius: Appearance.radS
            color: Colors.surface2
            border.width: 1
            border.color: Colors.hairline

            Behavior on Layout.preferredHeight {
                NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: menuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                spacing: 2

                Repeater {
                    model: ScriptModel {
                        values: dp.devices
                        comparisonMode: ObjectComparison.Identity
                    }
                    Rectangle {
                        id: opt
                        required property var modelData
                        readonly property bool isCurrent: dp.currentDevice && dp.currentDevice.id === opt.modelData.id

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: Appearance.radInner(Appearance.radS, 4)
                        color: opt.isCurrent
                            ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.20)
                            : (optMa.containsMouse ? Colors.fill2 : "transparent")
                        Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 10

                            Text {
                                text: root.deviceIcon(opt.modelData, dp.isSink)
                                color: opt.isCurrent ? Colors.accentInk : Colors.label2
                                font.family: Appearance.font; font.pixelSize: Appearance.fsS
                            }
                            Text {
                                Layout.fillWidth: true
                                text: root.shortName(opt.modelData, "")
                                color: opt.isCurrent ? Colors.label : Colors.label2
                                elide: Text.ElideRight
                                font.family: Appearance.fontUI; font.pixelSize: Appearance.fsS
                                font.weight: opt.isCurrent ? Appearance.wMedium : Appearance.wRegular
                            }
                            Text {
                                visible: opt.isCurrent
                                text: Icons.yes
                                color: Colors.accentInk
                                font.family: Appearance.font; font.pixelSize: Appearance.fsS
                            }
                        }

                        MouseArea {
                            id: optMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dp.picked(opt.modelData)
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors { fill: parent; leftMargin: 22; rightMargin: 20; topMargin: 20; bottomMargin: 18 }
        spacing: 12

        // ─────────────── top volume bar ───────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: Appearance.radM
            color: Colors.surface1
            border.width: 1
            border.color: Colors.hairline

            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
                spacing: 10

                // Clickable Volume pill badge (toggles mute)
                Rectangle {
                    id: volBadge
                    implicitWidth: badgeRow.implicitWidth + 18
                    implicitHeight: 30
                    radius: Appearance.radPill
                    color: ShellState.muted
                        ? Colors.fill3
                        : (volBadgeMa.containsMouse
                            ? Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.34)
                            : Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.22))
                    border.width: 1
                    border.color: ShellState.muted
                        ? Colors.hairline
                        : Qt.rgba(Colors.accent.r, Colors.accent.g, Colors.accent.b, 0.50)
                    Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                    RowLayout {
                        id: badgeRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: ShellState.muted ? Icons.volMute : Icons.volHigh
                            color: ShellState.muted ? Colors.label3 : Colors.accentInk
                            font.family: Appearance.font; font.pixelSize: Appearance.fsS
                        }
                        Text {
                            text: I18n.tr("Volumen")
                            color: ShellState.muted ? Colors.label3 : Colors.label
                            font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXS
                            font.weight: Appearance.wSemi
                        }
                    }

                    MouseArea {
                        id: volBadgeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.toggleMute()
                    }
                }

                // Master volume slider track
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property real shown: ShellState.muted ? 0 : Math.min(100, ShellState.vol)
                    property real animVal: shown
                    Behavior on animVal {
                        enabled: !masterDrag.pressed
                        NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        id: mTrack
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Colors.fill3

                        Rectangle {
                            id: mFill
                            width: mTrack.width * Math.max(0, Math.min(1, parent.parent.animVal / 100))
                            height: parent.height
                            radius: parent.radius
                            color: ShellState.muted ? Colors.label4 : Colors.accent
                        }

                        Rectangle {
                            width: 13; height: 13; radius: 6.5
                            color: Colors.label
                            x: Math.max(0, Math.min(mTrack.width - width, mFill.width - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            scale: masterDrag.pressed ? 1.15 : (masterDrag.containsMouse ? 1.05 : 1)
                            Behavior on scale { NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        id: masterDrag
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function emit(x) { ShellState.setVolume(Math.max(0, Math.min(100, (x / mTrack.width) * 100))); }
                        onPressed: function (m) { emit(m.x); }
                        onPositionChanged: function (m) { if (pressed) emit(m.x); }
                        onWheel: function (w) {
                            const cur = ShellState.muted ? 0 : ShellState.vol;
                            ShellState.setVolume(Math.max(0, Math.min(100, cur + (w.angleDelta.y > 0 ? 5 : -5))));
                        }
                    }
                }

                Text {
                    text: (ShellState.muted ? 0 : ShellState.vol) + "%"
                    color: Colors.label2
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXS
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        // ─────────────── scrollable sections ───────────────
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: bodyCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 4 }

            ColumnLayout {
                id: bodyCol
                width: parent.width
                spacing: 12

                // ── Input (Mic) ──
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: I18n.tr("Entrada (Mic)")
                            color: Colors.label
                            font.family: Appearance.fontUI; font.pixelSize: Appearance.fsM
                            font.weight: Appearance.wMedium
                        }
                        PeakBars {
                            count: 7
                            level: sourcePeak.peak
                            active: root.active && !!root.source && !root.micMuted
                            barColor: Colors.ok
                        }
                        Item { Layout.fillWidth: true }
                        PillSwitch {
                            checked: !!root.source && !root.micMuted
                            enabled: !!root.source
                            onToggled: root.toggleMicMute()
                        }
                    }

                    DevicePicker {
                        isSink: false
                        devices: root.sources
                        currentDevice: root.source
                        emptyLabel: I18n.tr("Sin micrófono")
                        open: ShellState.audioInputOpen
                        onToggleOpen: {
                            ShellState.audioInputOpen = !ShellState.audioInputOpen;
                            if (ShellState.audioInputOpen) ShellState.audioOutputOpen = false;
                        }
                        onPicked: function (dev) {
                            Pipewire.preferredDefaultAudioSource = dev;
                            ShellState.audioInputOpen = false;
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Colors.hairline }

                // ── Output (Speaker) ──
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: I18n.tr("Salida (Altavoz)")
                            color: Colors.label
                            font.family: Appearance.fontUI; font.pixelSize: Appearance.fsM
                            font.weight: Appearance.wMedium
                        }
                        Item { Layout.fillWidth: true }
                        PillSwitch {
                            checked: !!root.sink && !ShellState.muted
                            enabled: !!root.sink
                            activeColor: Colors.ok
                            onToggled: ShellState.toggleMute()
                        }
                    }

                    DevicePicker {
                        isSink: true
                        devices: root.sinks
                        currentDevice: root.sink
                        emptyLabel: I18n.tr("Sin salida de audio")
                        open: ShellState.audioOutputOpen
                        onToggleOpen: {
                            ShellState.audioOutputOpen = !ShellState.audioOutputOpen;
                            if (ShellState.audioOutputOpen) ShellState.audioInputOpen = false;
                        }
                        onPicked: function (dev) {
                            Pipewire.preferredDefaultAudioSink = dev;
                            ShellState.audioOutputOpen = false;
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Colors.hairline }

                // ── App-Based Audio ──
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: I18n.tr("Audio por aplicación")
                            color: Colors.label
                            font.family: Appearance.fontUI; font.pixelSize: Appearance.fsM
                            font.weight: Appearance.wMedium
                        }
                        Item { Layout.fillWidth: true }
                        PillSwitch {
                            checked: root.streams.length > 0 && !root.allStreamsMuted
                            enabled: root.streams.length > 0
                            onToggled: root.toggleAllStreamsMute()
                        }
                    }

                    Repeater {
                        model: ScriptModel {
                            values: root.streams
                            comparisonMode: ObjectComparison.Identity
                        }

                        Rectangle {
                            id: appRow
                            required property var modelData
                            readonly property var aud: modelData.audio
                            readonly property bool isMuted: aud ? aud.muted : false
                            readonly property real pct: (aud && !isMuted) ? Math.max(0, Math.min(100, aud.volume * 100)) : 0
                            readonly property string iconSrc: root.streamIconPath(modelData)

                            property real shown: pct
                            Behavior on shown {
                                enabled: !appDrag.pressed
                                NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic }
                            }

                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: Appearance.radS
                            color: appHover.containsMouse ? Colors.fill2 : Colors.fill3
                            Behavior on color { ColorAnimation { duration: Appearance.mQuick; easing.type: Easing.OutQuad } }

                            MouseArea {
                                id: appHover
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 12 }
                                spacing: 10

                                // App icon (falls back to speaker glyph if theme icon missing)
                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    Image {
                                        id: appImg
                                        anchors.fill: parent
                                        source: appRow.iconSrc
                                        sourceSize: Qt.size(22, 22)
                                        smooth: true
                                        visible: status === Image.Ready
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !appImg.visible
                                        text: Icons.speaker
                                        color: Colors.accentInk
                                        font.family: Appearance.font; font.pixelSize: Appearance.fsM
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 130
                                    text: root.streamName(appRow.modelData)
                                    color: appRow.isMuted ? Colors.label3 : Colors.label
                                    elide: Text.ElideRight
                                    font.family: Appearance.fontUI; font.pixelSize: Appearance.fsS
                                    font.weight: Appearance.wMedium
                                }

                                // Stream mute toggle
                                Text {
                                    text: appRow.isMuted ? Icons.volMute : Icons.volLow
                                    color: muteMa.containsMouse ? Colors.accentInk : (appRow.isMuted ? Colors.label3 : Colors.label2)
                                    font.family: Appearance.font; font.pixelSize: Appearance.fsS
                                    MouseArea {
                                        id: muteMa
                                        anchors.fill: parent; anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (appRow.aud) appRow.aud.muted = !appRow.aud.muted
                                    }
                                }

                                // Per-app volume slider
                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        id: sTrack
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        height: 5
                                        radius: 2.5
                                        color: Colors.fill1

                                        Rectangle {
                                            id: sFill
                                            width: sTrack.width * Math.max(0, Math.min(1, appRow.shown / 100))
                                            height: parent.height
                                            radius: parent.radius
                                            color: appRow.isMuted ? Colors.label4 : Colors.accent
                                        }

                                        Rectangle {
                                            width: 11; height: 11; radius: 5.5
                                            color: Colors.label
                                            x: Math.max(0, Math.min(sTrack.width - width, sFill.width - width / 2))
                                            anchors.verticalCenter: parent.verticalCenter
                                            scale: appDrag.pressed ? 1.15 : 1
                                            Behavior on scale { NumberAnimation { duration: Appearance.mQuick; easing.type: Easing.OutCubic } }
                                        }
                                    }

                                    MouseArea {
                                        id: appDrag
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        function setVol(x) {
                                            if (!appRow.aud) return;
                                            appRow.aud.muted = false;
                                            appRow.aud.volume = Math.max(0, Math.min(1.0, x / sTrack.width));
                                        }
                                        onPressed: function (m) { setVol(m.x); }
                                        onPositionChanged: function (m) { if (pressed) setVol(m.x); }
                                        onWheel: function (w) {
                                            if (!appRow.aud) return;
                                            appRow.aud.muted = false;
                                            appRow.aud.volume = Math.max(0, Math.min(1.0, appRow.aud.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)));
                                        }
                                    }
                                }

                                Text {
                                    text: Math.round(appRow.shown) + "%"
                                    color: Colors.label3
                                    Layout.preferredWidth: 32
                                    horizontalAlignment: Text.AlignRight
                                    font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXXS
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        visible: root.streams.length === 0
                        text: I18n.tr("Ninguna aplicación está reproduciendo audio")
                        color: Colors.label3
                        horizontalAlignment: Text.AlignHCenter
                        font.family: Appearance.fontUI; font.pixelSize: Appearance.fsXS
                    }
                }
            }
        }
    }
}
