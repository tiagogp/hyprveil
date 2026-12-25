// PipeWire devices, application streams, and their individual volume and mute controls.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import ".."

Section {
    id: root
    glyph: "\u{f057e}"
    title: "Som"
    property bool active: false

    function hasType(node, flag) {
        return node !== null && (node.type & flag) === flag;
    }

    function nodeTitle(node) {
        if (!node) return "";
        if (node.isStream) return node.properties?.["application.name"] || node.description || node.name || "Aplicativo";
        return node.description || node.nickname || node.name || "Dispositivo de áudio";
    }

    function nodesOfType(predicate) {
        return Pipewire.nodes.values.filter(n => n.audio && predicate(n))
            .sort((a, b) => root.nodeTitle(a).localeCompare(root.nodeTitle(b)));
    }

    readonly property var outputDevices: nodesOfType(
        n => !n.isStream && root.hasType(n, PwNodeType.AudioSink))
    readonly property var inputDevices: nodesOfType(
        n => !n.isStream && root.hasType(n, PwNodeType.AudioSource))
    readonly property var streams: nodesOfType(
        n => n.isStream && (root.hasType(n, PwNodeType.AudioOutStream)
            || root.hasType(n, PwNodeType.AudioInStream)))

    PwObjectTracker {
        objects: root.active ? root.outputDevices.concat(root.inputDevices, root.streams) : []
    }

    component AudioGroup: ColumnLayout {
        id: group
        required property string heading
        required property var nodes
        required property string kind
        property string emptyText: ""

        Layout.fillWidth: true
        spacing: Tokens.spacing2

        Text {
            renderType: Text.CurveRendering
            Layout.fillWidth: true
            text: group.heading
            color: Tokens.text
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textSm
            font.weight: Tokens.weightSemibold
        }

        Text {
            renderType: Text.CurveRendering
            visible: group.nodes.length === 0
            Layout.fillWidth: true
            text: group.emptyText
            color: Tokens.muted
            wrapMode: Text.WordWrap
            font.family: Tokens.fontUi
            font.pixelSize: Tokens.textXs
        }

        Repeater {
            model: ScriptModel { values: group.nodes }

            Rectangle {
                id: device
                required property var modelData
                readonly property bool selectable: group.kind !== "stream"
                readonly property bool input: group.kind === "input"
                    || root.hasType(modelData, PwNodeType.AudioInStream)
                readonly property bool current: selectable && modelData === (input
                    ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink)
                readonly property bool muted: modelData?.audio?.muted ?? false
                readonly property string name: root.nodeTitle(modelData)
                readonly property string media: selectable ? "" : modelData?.properties?.["media.name"] ?? ""
                readonly property string appIcon: selectable ? "" : Quickshell.iconPath(
                    modelData?.properties?.["application.icon-name"]
                    || (modelData?.properties?.["application.process.binary"] ?? "").toLowerCase(), true)
                readonly property string muteAction: (muted ? "Reativar " : "Silenciar ") + name

                Layout.fillWidth: true
                implicitHeight: controls.implicitHeight + Tokens.spacing2h * 2
                radius: Tokens.radiusMd
                antialiasing: true
                color: device.current ? Qt.alpha(Accent.accent, 0.17) : Tokens.card

                function selectDefault() {
                    if (!selectable) return;
                    if (input) Pipewire.preferredDefaultAudioSource = modelData;
                    else Pipewire.preferredDefaultAudioSink = modelData;
                }

                function toggleMute() {
                    if (modelData.audio) modelData.audio.muted = !muted;
                }

                ColumnLayout {
                    id: controls
                    anchors.fill: parent
                    anchors.margins: Tokens.spacing2h
                    spacing: Tokens.spacing1

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing2

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Tokens.radiusSm
                            activeFocusOnTab: device.selectable
                            color: selectMouse.containsMouse ? Tokens.controlHover : "transparent"
                            border.width: activeFocus ? 2 : 0
                            border.color: Tokens.text

                            Accessible.role: device.selectable ? Accessible.Button : Accessible.NoRole
                            Accessible.name: (device.input ? "Usar como entrada padrão: " : "Usar como saída padrão: ") + device.name
                            Accessible.description: device.current ? "Em uso" : ""
                            Accessible.onPressAction: device.selectDefault()
                            Keys.onReturnPressed: device.selectDefault()
                            Keys.onSpacePressed: device.selectDefault()
                            Keys.onPressed: event => {
                                if (event.key !== Qt.Key_M) return;
                                device.toggleMute();
                                event.accepted = true;
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Tokens.spacing1
                                anchors.rightMargin: Tokens.spacing1
                                spacing: Tokens.spacing2
                                Image {
                                    visible: device.appIcon !== ""
                                    source: device.appIcon
                                    sourceSize { width: 22; height: 22 }
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    opacity: device.muted ? 0.4 : 1
                                }
                                Glyph {
                                    visible: device.appIcon === ""
                                    Layout.preferredWidth: 22
                                    horizontalAlignment: Text.AlignHCenter
                                    text: device.input ? "\u{f036c}"
                                        : device.selectable ? "\u{f057e}" : "\u{f000c}"
                                    size: Tokens.iconSm
                                    color: device.current ? Accent.accentOnChrome : Tokens.muted
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        renderType: Text.CurveRendering
                                        Layout.fillWidth: true
                                        text: device.name
                                        textFormat: Text.PlainText
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.textSm
                                        font.weight: Tokens.weightSemibold
                                        color: Tokens.text
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        renderType: Text.CurveRendering
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: device.current ? "Em uso" : device.media
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: Tokens.muted
                                        font.family: Tokens.fontUi
                                        font.pixelSize: Tokens.text2xs
                                    }
                                }
                            }

                            MouseArea {
                                id: selectMouse
                                anchors.fill: parent
                                acceptedButtons: device.selectable
                                    ? Qt.LeftButton | Qt.MiddleButton : Qt.MiddleButton
                                hoverEnabled: device.selectable
                                cursorShape: device.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: event => {
                                    if (event.button === Qt.MiddleButton) device.toggleMute();
                                    else device.selectDefault();
                                }
                            }
                        }

                        Button {
                            glyph: device.input
                                ? (device.muted ? "\u{f036d}" : "\u{f036c}")
                                : (device.muted ? "\u{f075f}" : "\u{f057e}")
                            accessibleName: device.muteAction
                            enabled: !!device.modelData?.audio
                            onClicked: device.toggleMute()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing3
                        AudioSlider {
                            id: slider
                            Layout.fillWidth: true
                            node: device.modelData
                            accessibleName: "Volume de " + device.name
                        }

                        Text {
                            renderType: Text.CurveRendering
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: Number.isFinite(device.modelData?.audio?.volume) ? Math.round(slider.value) + "%" : "—"
                            color: Tokens.text
                            font.family: Tokens.fontUi
                            font.pixelSize: Tokens.textSm
                            font.weight: Tokens.weightSemibold
                        }
                    }
                }
            }
        }
    }

    Text {
        renderType: Text.CurveRendering
        Layout.fillWidth: true
        visible: !Pipewire.ready
        text: "Serviço de áudio indisponível"
        color: Tokens.muted
        font.family: Tokens.fontUi
        font.pixelSize: Tokens.textSm
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: Pipewire.ready
        spacing: Tokens.spacing4

        AudioGroup {
            heading: "Saída"
            kind: "output"
            nodes: root.outputDevices
            emptyText: "Nenhuma saída de áudio"
        }
        AudioGroup {
            heading: "Entrada"
            kind: "input"
            nodes: root.inputDevices
            emptyText: "Nenhuma entrada de áudio"
        }
        AudioGroup {
            visible: root.streams.length > 0
            heading: "Aplicativos"
            kind: "stream"
            nodes: root.streams
        }
    }
}
