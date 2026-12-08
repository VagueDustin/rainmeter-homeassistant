/*
 * HA Status Board - KDE Plasma 6 port of the Rainmeter skin from
 * https://github.com/VagueDustin/rainmeter-homeassistant (MIT).
 *
 * A clock with two rows underneath, both driven entirely by
 * /local/statusboard.json from the unchanged Home Assistant package:
 *   STATS  up to 4 slots: the first one large, the rest beside it
 *   CHIPS  up to 6 slots: a coloured dot, a name and a sub-line
 * Empty slots hide, empty rows collapse, and the board follows: it is as
 * wide as its content (capped by panelWidth and the widget's own width)
 * and as tall. There is no panel by default: a soft shadow in the shape of
 * the text (Glow.qml) keeps it readable on any wallpaper; showPanel brings
 * the frosted glass (Frost.qml) or plain panel back.
 * Time and date come from this machine, so the clock keeps ticking if HA
 * goes away.
 *
 * Sharpness: every size goes through px() (uiScale) and fs() (never under
 * minTextSize), so the board can be scaled up for a projector or TV. Text is
 * drawn hinted (NativeRendering, full hinting) with a 1 px raised shadow; a
 * blurred halo rendered through a layer left a haze around every letter, which
 * a large 1080p screen makes very visible.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property var cfg: Plasmoid.configuration
    readonly property string haUrl: (cfg.haUrl || "").replace(/\/+$/, "")

    property var stats: []
    property var chips: []
    property double lastTs: 0          // write-time epoch stamped by write_json.py
    property double now: Date.now()

    // The heartbeat keeps "ts" advancing every 5 minutes even when nothing
    // changes, so silence beyond staleSecs means the pipeline is dead.
    readonly property bool stale: lastTs === 0 || (now / 1000 - lastTs) > cfg.staleSecs

    property var pending: null
    property double pendingSince: 0

    // Sizes: px() scales a 1x design value by uiScale; fs() is px() for text, never under minTextSize.
    function px(n) { return Math.round(n * (cfg.uiScale > 0 ? cfg.uiScale : 1)) }
    function fs(n) { return Math.max(cfg.minTextSize || 0, px(n)) }

    // Crisp text: hinted glyphs on whole pixels and a hard 1 px shadow (no layer, no blur).
    component Txt: Text {
        renderType: Text.NativeRendering
        font.hintingPreference: Font.PreferFullHinting
        font.family: root.cfg.fontFamily
        style: Text.Raised
        styleColor: root.cfg.shadowColor
    }

    // HA sends Rainmeter-style "r,g,b" (optionally ",a") strings.
    function rgb(s, fallback) {
        const p = String(s || "").split(",").map(Number)
        if (p.length < 3 || p.some(isNaN)) return fallback
        return Qt.rgba(p[0] / 255, p[1] / 255, p[2] / 255, p.length > 3 ? p[3] / 255 : 1)
    }

    function apply(d) {
        const sc = Math.min(4, parseInt(d.stat_count) || 0)
        const cc = Math.min(6, parseInt(d.chip_count) || 0)
        const s = [], c = []
        for (let i = 1; i <= sc; i++)
            s.push({ label: d["s" + i + "_label"] || "", value: d["s" + i + "_value"] || "",
                     color: rgb(d["s" + i + "_color"], "white") })
        for (let i = 1; i <= cc; i++)
            c.push({ name: d["c" + i + "_name"] || "", sub: d["c" + i + "_sub"] || "",
                     color: rgb(d["c" + i + "_color"], "white") })
        stats = s
        chips = c
        lastTs = parseInt(d.ts) || 0
    }

    function fetchNow() {
        if (!haUrl) return
        if (pending) {
            if (Date.now() - pendingSince < 10000) return
            pending.abort()
            pending = null
        }
        const xhr = new XMLHttpRequest()
        pending = xhr
        pendingSince = Date.now()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (pending === xhr) pending = null
            // On failure keep the last payload: its ageing "ts" trips the
            // stale notice, exactly like the Rainmeter skin.
            if (xhr.status === 200) {
                try { apply(JSON.parse(xhr.responseText)) } catch (e) {}
            }
        }
        xhr.open("GET", haUrl + "/local/statusboard.json?t=" + Date.now())
        xhr.send()
    }

    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: root.now = Date.now()
    }
    Timer {
        interval: Math.max(2, root.cfg.pollSeconds) * 1000
        running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.fetchNow()
    }

    fullRepresentation: Item {
        id: stage
        Layout.preferredWidth: board.naturalWidth
        Layout.preferredHeight: board.naturalHeight
        Layout.minimumWidth: root.px(200)
        Layout.minimumHeight: root.px(120)

        readonly property color muted: root.cfg.mutedColor
        readonly property bool panel: root.cfg.showPanel
        // Padding inside the panel; without one the text sits on the board's own edge.
        readonly property int padX: panel ? root.px(18) : 0
        readonly property int padY: panel ? root.px(12) : 0
        // The text lines up on the same side the board does.
        readonly property int hAlign: root.cfg.position === 0 ? Qt.AlignLeft
                                    : root.cfg.position === 2 ? Qt.AlignRight
                                    : Qt.AlignHCenter

        Item {
            id: board
            objectName: "board"
            // Sized to the content, never wider than panelWidth or the widget.
            readonly property real naturalWidth: Math.min(root.px(root.cfg.panelWidth), Math.ceil(content.implicitWidth) + 2 * stage.padX)
            readonly property real naturalHeight: Math.ceil(content.implicitHeight) + 2 * stage.padY
            width: Math.min(stage.width, naturalWidth)
            height: naturalHeight
            y: 0
            x: root.cfg.position === 0 ? 0
             : root.cfg.position === 2 ? stage.width - width
             : Math.round((stage.width - width) / 2)
            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            // Optional panel: frosted glass (Frost.qml) or the plain translucent colour.
            Frost {
                objectName: "frost"
                anchors.fill: parent
                visible: stage.panel && root.cfg.frosted
                radius: root.px(root.cfg.radius)
                tint: root.cfg.frostTint
            }
            Rectangle {
                anchors.fill: parent
                visible: stage.panel && !root.cfg.frosted
                radius: root.px(root.cfg.radius)
                color: root.cfg.panelColor
            }

            // Without a panel, a soft shadow in the shape of the text (Glow.qml) carries readability.
            Glow {
                objectName: "glow"
                anchors.fill: content
                source: content
                unit: root.cfg.uiScale > 0 ? root.cfg.uiScale : 1
                visible: root.cfg.softShadow && !stage.panel
            }

            ColumnLayout {
                id: content
                objectName: "content"
                anchors.top: parent.top
                anchors.topMargin: stage.padY
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: stage.padX
                anchors.rightMargin: stage.padX
                spacing: 0

                // ---- clock: big digits, a small AM/PM beside them ----
                RowLayout {
                    id: clock
                    Layout.alignment: stage.hAlign
                    // The big font's line box is much taller than its digits.
                    Layout.topMargin: -root.px(14)
                    Layout.bottomMargin: -root.px(9)
                    spacing: root.px(6)

                    readonly property string full: Qt.formatTime(new Date(root.now), root.cfg.clockFormat)
                    readonly property string marker: Qt.formatTime(new Date(root.now), "AP")
                    readonly property bool split: marker !== "" && full.length > marker.length
                                                  && full.toUpperCase().endsWith(marker.toUpperCase())

                    Txt {
                        Layout.alignment: Qt.AlignBaseline
                        text: clock.split ? clock.full.slice(0, clock.full.length - clock.marker.length).trim() : clock.full
                        color: "white"
                        font.pixelSize: root.px(61)
                        font.weight: Font.DemiBold
                    }
                    Txt {
                        Layout.alignment: Qt.AlignBaseline
                        visible: clock.split
                        text: clock.split ? clock.full.slice(clock.full.length - clock.marker.length) : ""
                        color: "white"
                        font.pixelSize: root.fs(21)
                        font.bold: true
                        font.letterSpacing: root.px(1.5)
                    }
                }
                Txt {
                    Layout.alignment: stage.hAlign
                    text: Qt.formatDate(new Date(root.now), root.cfg.dateFormat)
                    color: stage.muted
                    font.pixelSize: root.fs(12)
                    font.bold: true
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: root.px(2.4)
                }

                // Short rule between the clock and the rows.
                Rectangle {
                    Layout.alignment: stage.hAlign
                    Layout.topMargin: root.px(12)
                    Layout.bottomMargin: root.px(6)
                    Layout.preferredWidth: root.px(35)
                    Layout.preferredHeight: Math.max(2, root.px(2))
                    radius: height / 2
                    color: "white"
                    visible: root.stale || root.stats.length > 0 || root.chips.length > 0
                }

                // ---- stale notice ----
                Txt {
                    Layout.alignment: stage.hAlign
                    visible: root.stale
                    text: root.lastTs === 0 ? i18n("WAITING FOR HOME ASSISTANT") : i18n("NO LINK - LIVE DATA PAUSED")
                    color: "#ff6e6e"
                    font.pixelSize: root.fs(13)
                    font.bold: true
                    font.letterSpacing: 1
                }

                // ---- stats: the first one large, the rest beside it on its baseline ----
                // Rows and columns take their natural width and only shrink,
                // eliding, when the board is capped narrower than the content.
                RowLayout {
                    objectName: "statsRow"
                    Layout.alignment: stage.hAlign
                    Layout.fillWidth: true
                    Layout.maximumWidth: implicitWidth
                    visible: !root.stale && root.stats.length > 0
                    spacing: root.px(11)
                    Repeater {
                        model: root.stats
                        ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: implicitWidth
                            Layout.maximumWidth: implicitWidth
                            Layout.alignment: Qt.AlignBaseline
                            baselineOffset: statValue.y + statValue.baselineOffset
                            spacing: -root.px(2)
                            Txt {
                                Layout.fillWidth: true
                                visible: modelData.label !== ""
                                text: modelData.label
                                color: stage.muted
                                elide: Text.ElideRight
                                font.pixelSize: root.fs(10)
                                font.bold: true
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: root.px(1.2)
                            }
                            Txt {
                                id: statValue
                                Layout.fillWidth: true
                                // Unlabelled small stats read as one line: "set 70° · Fan".
                                text: (index >= 2 && modelData.label === "" ? "·  " : "") + modelData.value
                                color: modelData.color
                                elide: Text.ElideRight
                                font.pixelSize: index === 0 ? root.px(27) : root.fs(16)
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                // ---- chips: a coloured dot, the name, a sub-line ----
                RowLayout {
                    objectName: "chipsRow"
                    Layout.alignment: stage.hAlign
                    Layout.topMargin: root.px(9)
                    Layout.fillWidth: true
                    Layout.maximumWidth: implicitWidth
                    visible: !root.stale && root.chips.length > 0
                    spacing: root.px(21)
                    Repeater {
                        model: root.chips
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: implicitWidth
                            Layout.maximumWidth: implicitWidth
                            Layout.alignment: Qt.AlignTop
                            spacing: -root.px(1)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.px(6)
                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: root.px(8)
                                    Layout.preferredHeight: root.px(8)
                                    radius: width / 2
                                    color: modelData.color
                                }
                                Txt {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: "white"
                                    elide: Text.ElideRight
                                    font.pixelSize: root.fs(14)
                                    font.bold: true
                                    font.letterSpacing: root.px(1.2)
                                }
                            }
                            Txt {
                                Layout.fillWidth: true
                                Layout.leftMargin: root.px(14)
                                visible: modelData.sub !== ""
                                text: modelData.sub
                                color: stage.muted
                                elide: Text.ElideRight
                                font.pixelSize: root.fs(12)
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }
    }
}
