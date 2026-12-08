/*
 * Soft shadow in the shape of `source` (shared by local.ha.statusboard and
 * local.ha.nowplaying; keep the two copies identical).
 *
 * This is what keeps text readable on a bright wallpaper without a panel.
 * Two parts sit under the text:
 *   shade  a dark cloud that hugs the words and fades out around them. A plain
 *          blur of thin letters is far too faint for this, so the blurred text
 *          is used as a mask over solid ink (which joins the letters into one
 *          even blob), and that blob is blurred again for a feathered edge.
 *   edge   a tight, dark blur that defines every letter.
 * Place it before `source` among its siblings, filling it, so the text itself
 * is still drawn natively (hinted, sharp) on top.
 *
 * It only ever samples the widget's own items. Sampling the wallpaper is what
 * crash-looped plasmashell (see Frost.qml), and blurring the visible text
 * itself is what left a haze around the letters.
 */
import QtQuick
import QtQuick.Effects

Item {
    id: glow

    property Item source
    // The widget's uiScale, so the shadow grows with the text.
    property real unit: 1
    property color color: "black"
    // How dark the shade gets right behind the text (0..1).
    property real strength: 0.3
    // Blur that joins the letters into one blob, in px at 1x.
    property real reach: 14
    // The blurred text's alpha at which the blob is solid; lower makes the blob fatter.
    property real feather: 0.03
    // Blur that feathers the blob's edge, in px at 1x.
    property real soften: 16

    // Room around the source for the shade to fade out in.
    readonly property int pad: Math.ceil((reach + soften) * unit * 1.5)

    Item {
        id: area
        x: -glow.pad
        y: -glow.pad
        width: glow.width + 2 * glow.pad
        height: glow.height + 2 * glow.pad

        ShaderEffectSource {
            id: tex
            anchors.fill: parent
            sourceItem: glow.visible ? glow.source : null
            sourceRect: Qt.rect(-glow.pad, -glow.pad, area.width, area.height)
            hideSource: false
            visible: false
        }

        // The text, blurred wide: only used as the shade's mask.
        MultiEffect {
            id: spread
            anchors.fill: parent
            source: tex
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1.0
            blurMax: Math.max(2, Math.round(glow.reach * glow.unit))
            visible: false
            layer.enabled: true
        }
        Rectangle {
            id: ink
            anchors.fill: parent
            color: glow.color
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            id: blob
            anchors.fill: parent
            source: ink
            autoPaddingEnabled: false
            visible: false
            layer.enabled: true
            maskEnabled: true
            maskSource: spread
            // The mask ramps from clear to solid as the blurred text's alpha
            // goes from 0 to `feather` (MultiEffect: the ramp ends at
            // min * (1 + spread) and is `spread` wide).
            maskThresholdMin: glow.feather / (1 + glow.feather)
            maskSpreadAtMin: glow.feather
        }
        // The blob, blurred again so it fades out smoothly.
        MultiEffect {
            anchors.fill: parent
            source: blob
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1.0
            blurMax: Math.max(2, Math.round(glow.soften * glow.unit))
            opacity: glow.strength
        }

        // Tight edge.
        Repeater {
            model: 1
            MultiEffect {
                opacity: 0.85
                anchors.fill: parent
                source: tex
                autoPaddingEnabled: false
                colorization: 1.0
                colorizationColor: glow.color
                blurEnabled: true
                blur: 1.0
                blurMax: Math.max(2, Math.round(4 * glow.unit))
            }
        }
    }
}
