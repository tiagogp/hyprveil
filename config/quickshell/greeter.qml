//@ pragma UseQApplication
// The login screen, run by greetd before anybody is logged in. It is the lock
// screen's sibling: same backdrop, clock, photo and field.
//
// Installed by `hyprveil login --install` as a root-owned copy; it runs as the
// greetd user and reads only pictures and colors from the person's desktop.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "Services"
import "Panel" as Controls

ShellRoot {
    id: root

    readonly property string shared: "/var/lib/hyprveil-login"
    property var users: []
    property var sessions: []
    property int userIndex: 0
    property int sessionIndex: 0
    readonly property var user: users[userIndex] ?? null
    readonly property var session: sessions[sessionIndex] ?? null

    property string entry: ""
    property bool answered: false
    property bool busy: false
    property bool capsLock: false
    property string failure: ""
    property string note: ""
    property string prompt: "Digite a senha"
    signal rejected()

    // In: the pieces arrive one by one. Out: they lift away and the screen goes
    // dark, which is what the session starts from. A timer, not the animation,
    // hands over, so nothing drawn here can keep anyone out.
    property bool leaving: false
    Cascade { id: cascade; soft: true; stagger: 80; length: 820; travel: Tokens.spacing6 }
    // Once per boot, not every time somebody signs out. Keys already count while it
    // plays, and the first one ends it.
    property bool intro: false
    signal skipIntro()
    function arrive(): void {
        root.intro = false;
        cascade.play();
        Quickshell.execDetached(["hyprctl", "keyword", "cursor:invisible", "false"]);
    }
    FileView { id: bootId; path: "/proc/sys/kernel/random/boot_id"; blockLoading: true; printErrors: false }
    FileView { id: motionProfile; path: root.shared + "/motion-profile"; blockLoading: true; printErrors: false }
    FileView { id: veilFile; path: root.shared + "/veil"; blockLoading: true; printErrors: false }
    FileView { id: introSeen; path: Quickshell.env("HOME") + "/hyprveil-intro"; blockLoading: true; printErrors: false }
    Component.onCompleted: {
        cascade.hide();
        root.intro = motionProfile.text().trim() !== "reduced" && bootId.text() !== "" && introSeen.text() !== bootId.text();
        if (root.intro) introSeen.setText(bootId.text());
        else root.arrive();
    }
    Timer { id: handOver; interval: Motion.duration(620) + 20; onTriggered: Qt.quit() }

    function reset(message: string): void {
        root.busy = false;
        root.entry = "";
        root.answered = false;
        root.note = "";
        root.prompt = "Digite a senha";
        root.failure = message;
        if (message !== "") root.rejected();
    }
    function pickUser(step: int): void {
        if (root.busy || root.users.length < 2) return;
        if (root.asking) root.abandon("");
        root.userIndex = (root.userIndex + step + root.users.length) % root.users.length;
        root.reset("");
    }
    function submit(): void {
        if (root.busy || !root.user) return;
        root.failure = "";
        root.busy = true;
        // A second prompt (a one-time code) continues the same conversation.
        if (root.asking) root.answer();
        else root.send({ type: "create_session", username: root.user.login });
    }

    // --- greetd, one request and one response at a time -------------------
    property var waiting: []
    // greetd is holding a conversation open for this user.
    property bool asking: false

    function send(request: var): void {
        root.waiting = root.waiting.concat([request.type]);
        greetd.write(JSON.stringify(request) + "\n");
    }
    function quoted(text: string): string {
        return "'" + text.replace(/'/g, "'\\''") + "'";
    }
    function answer(): void {
        root.asking = false;
        root.answered = true;
        root.send({ type: "post_auth_message_response", response: root.entry });
        root.entry = "";
    }
    function abandon(message: string): void {
        root.asking = false;
        root.send({ type: "cancel_session" });
        root.reset(message);
    }
    function receive(line: string): void {
        const request = root.waiting[0];
        root.waiting = root.waiting.slice(1);
        // Cancelling after a refusal is only tidying up; greetd may object.
        if (request === "cancel_session") return;
        const reply = JSON.parse(line);
        if (reply.type === "error") {
            root.abandon(reply.error_type === "auth_error" ? "Senha incorreta" : "Não foi possível entrar");
        } else if (reply.type === "auth_message") {
            const text = (reply.auth_message ?? "").trim();
            if (reply.auth_message_type === "secret" || reply.auth_message_type === "visible") {
                if (!root.answered) { root.answer(); return; }
                root.asking = true;
                root.prompt = text.replace(/:$/, "") || "Código";
                root.busy = false;
            } else {
                // "Place your finger on the reader": show it and carry on.
                root.note = text;
                root.send({ type: "post_auth_message_response", response: null });
            }
        } else if (request === "start_session") {
            Quickshell.execDetached(["touch", Quickshell.env("HYPRVEIL_LOGIN_READY") || "/dev/null"]);
            root.leaving = true;
            root.busy = false;
            handOver.start();
        } else if (!root.session) {
            root.abandon("Nenhuma sessão instalada");
        } else {
            memory.setText(JSON.stringify({ user: root.user.login, session: root.session.id }));
            root.send({
                type: "start_session",
                // greetd joins these words and hands them to a shell, so the
                // script has to arrive already quoted.
                cmd: ["/bin/bash", "-lc", root.quoted("exec systemd-cat -t hyprveil-session " + root.session.exec)],
                env: ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=" + root.session.names,
                    "XDG_SESSION_DESKTOP=" + root.session.id, "DESKTOP_SESSION=" + root.session.id]
            });
        }
    }

    Process {
        id: greetd
        running: true
        stdinEnabled: true
        command: ["/usr/share/hyprveil-login/greetd-client.py"]
        stdout: SplitParser { onRead: line => root.receive(line) }
        // Without it no password can work; start over rather than sit there.
        onExited: { root.waiting = []; root.asking = false; root.reset("Não foi possível entrar"); revive.restart(); }
    }
    Timer { id: revive; interval: 1000; onTriggered: greetd.running = true }

    FileView {
        id: memory
        path: Quickshell.env("HOME") + "/hyprveil-last.json"
        blockLoading: true
        printErrors: false
    }

    function recall(): void {
        let last = {};
        try { last = JSON.parse(memory.text()); } catch (_) {}
        root.userIndex = Math.max(0, root.users.findIndex(u => u.login === last.user));
        const known = root.sessions.findIndex(s => s.id === last.session);
        root.sessionIndex = known >= 0 ? known : Math.max(0, root.sessions.findIndex(s => s.id === "hyprland"));
    }

    Process {
        running: true
        command: ["sh", "-c",
            "getent passwd | awk -F: '$3>=1000 && $3<60000 && $7 !~ /(nologin|false)$/ {split($5,g,\",\"); print \"U\\t\" $1 \"\\t\" (g[1] ? g[1] : $1)}'; " +
            "for f in /usr/share/wayland-sessions/*.desktop; do [ -r \"$f\" ] || continue; " +
            "awk -v id=\"$(basename \"$f\" .desktop)\" -F= '/^\\[/ {on = ($0 == \"[Desktop Entry]\")} !on {next} " +
            "$1==\"Name\" {n=$2} $1==\"Exec\" {sub(/^Exec=/,\"\"); e=$0} $1==\"DesktopNames\" {d=$2} ($1==\"Hidden\"||$1==\"NoDisplay\") && $2==\"true\" {h=1} " +
            "END {if (!h && e) print \"S\\t\" id \"\\t\" n \"\\t\" e \"\\t\" d}' \"$f\"; done; " +
            "cat /sys/class/leds/*::capslock/brightness 2>/dev/null | sort -rn | head -1 | sed 's/^/C\\t/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = text.split("\n").map(l => l.split("\t"));
                root.users = rows.filter(r => r[0] === "U").map(r => ({ login: r[1], name: r[2] }));
                root.sessions = rows.filter(r => r[0] === "S").map(r => ({
                    id: r[1], name: r[2], exec: r[3].replace(/\s*%[a-zA-Z]/g, ""),
                    names: (r[4] || r[2]).replace(/;+$/, "").replace(/;/g, ":")
                }));
                root.capsLock = rows.some(r => r[0] === "C" && r[1].trim() === "1");
                root.recall();
            }
        }
    }

    // Tells the wrapper the screen came up and stayed, or that someone got in, so
    // it keeps the text login away. A crash right after the first frame is a failure.
    Process { id: ready; command: ["sh", "-c", 'sleep 1; hyprctl dismissnotify; sleep 2; kill -0 "$PPID" && touch "$1"', "ready",
            Quickshell.env("HYPRVEIL_LOGIN_READY") || "/dev/null"] }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            // One screen asks; the others only carry the backdrop and the clock.
            readonly property bool primary: modelData === Quickshell.screens[0]
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "#060607"
            WlrLayershell.namespace: "hyprveil-login"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                id: keys
                property real lift: root.leaving ? Tokens.spacing8 : 0
                Behavior on lift { NumberAnimation { duration: Motion.duration(600); easing.type: Easing.InOutSine } }
                anchors.fill: parent
                focus: true
                opacity: 0
                Component.onCompleted: { opacity = Qt.binding(() => root.leaving ? 0 : 1); forceActiveFocus(); ready.running = true; }
                Behavior on opacity { NumberAnimation { duration: Motion.duration(600); easing.type: Easing.InOutSine } }

                Keys.onPressed: event => {
                    event.accepted = true;
                    root.skipIntro();
                    if (event.key === Qt.Key_CapsLock) { root.capsLock = !root.capsLock; return; }
                    if (/^[A-Za-z]$/.test(event.text))
                        root.capsLock = (event.text === event.text.toUpperCase()) !== ((event.modifiers & Qt.ShiftModifier) !== 0);
                    if (root.busy || root.leaving) return;
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.submit();
                    else if (event.key === Qt.Key_Backspace) { root.entry = root.entry.slice(0, -1); root.failure = ""; }
                    else if (event.key === Qt.Key_Escape) {
                        if (root.asking) root.abandon("");
                        else root.reset("");
                    }
                    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) root.pickUser(-1);
                    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) root.pickUser(1);
                    else if (event.text.length > 0 && !/[\u0000-\u001f\u007f]/.test(event.text)) {
                        root.entry += event.text;
                        root.failure = "";
                    }
                }

                Backdrop {
                    anchors.fill: parent
                    source: "file://" + root.shared + "/wallpaper"
                    veilName: veilFile.text().trim()
                }
                MouseArea { anchors.fill: parent; onPressed: { keys.forceActiveFocus(); root.skipIntro(); } }

                BigClock {
                    opacity: cascade.at(0)
                    transform: Translate { y: -cascade.offset(0) - keys.lift }
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(parent.height * 0.12)
                    size: Math.min(Tokens.textClock * 1.25, parent.height * 0.15)
                }

                ColumnLayout {
                    visible: win.primary
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(Math.min(parent.height * 0.54, parent.height - height - 100))
                    spacing: 0
                    transform: Translate { y: keys.lift }

                    RowLayout {
                        opacity: cascade.at(1)
                        transform: Translate { y: cascade.offset(1) }
                        Layout.alignment: Qt.AlignHCenter
                        spacing: Tokens.spacing4
                        Repeater {
                            model: root.users
                            Avatar {
                                id: face
                                required property var modelData
                                required property int index
                                readonly property bool current: index === root.userIndex
                                Glide { id: grow; to: face.current ? 1 : 0; rest: 0.003; response: 420 }
                                size: 56 + 28 * grow.value
                                opacity: 0.55 + 0.45 * grow.value
                                name: modelData.name
                                Process {
                                    running: true
                                    command: ["sh", "-c", '[ "$(cat "$2/owner" 2>/dev/null)" = "$1" ] && [ -r "$2/face" ] && { echo "$2/face"; exit; }; ' +
                                        '[ -r "/var/lib/AccountsService/icons/$1" ] && echo "/var/lib/AccountsService/icons/$1"; true',
                                        "face", face.modelData.login, root.shared]
                                    stdout: StdioCollector { onStreamFinished: face.photo = text.trim() }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !face.current
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pickUser(face.index - root.userIndex)
                                }
                            }
                        }
                    }
                    Text {
                        opacity: cascade.at(2)
                        transform: Translate { y: cascade.offset(2) }
                        renderType: Text.CurveRendering
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing3
                        text: root.user?.name ?? ""
                        textFormat: Text.PlainText
                        font.family: Tokens.fontTitle
                        font.pixelSize: Tokens.textLg
                        font.weight: Tokens.weightSemibold
                        color: Tokens.text
                    }
                    PasswordField {
                        id: field
                        opacity: cascade.at(3)
                        done: root.leaving
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing4
                        count: root.entry.length
                        busy: root.busy
                        busyText: "Entrando"
                        prompt: root.prompt
                        failure: root.failure
                        live: keys.activeFocus
                        onSubmitted: root.submit()
                        Connections { target: root; function onRejected() { field.shake(); } }
                    }
                    Text {
                        renderType: Text.CurveRendering
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing3
                        opacity: root.capsLock || root.note !== "" ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.duration(380); easing.type: Easing.InOutSine } }
                        textFormat: Text.PlainText
                        text: root.capsLock ? "Caps Lock ligado" : root.note
                        font.family: Tokens.fontUi
                        font.pixelSize: Tokens.textXs
                        color: Tokens.warning
                    }
                }

                RowLayout {
                    visible: win.primary
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Tokens.spacing8 }
                    spacing: Tokens.spacing2
                    opacity: cascade.at(5)
                    transform: Translate { y: cascade.offset(5) }
                    Controls.Button {
                        visible: root.sessions.length > 0
                        glyph: "\u{f0379}"
                        text: root.session?.name ?? ""
                        accessibleName: "Sessão: " + text
                        enabled: root.sessions.length > 1 && !root.busy
                        activeFocusOnTab: false
                        onClicked: { root.sessionIndex = (root.sessionIndex + 1) % root.sessions.length; keys.forceActiveFocus(); }
                    }
                    Item { Layout.fillWidth: true }
                    // Two clicks, because there is no dialog to undo a slip.
                    component PowerButton: Controls.Button {
                        id: power
                        property string label: ""
                        property string verb: ""
                        property bool armed: false
                        quiet: !armed
                        primary: armed
                        text: armed ? "Clique de novo para " + label : ""
                        accessibleName: label
                        activeFocusOnTab: false
                        onClicked: {
                            if (armed) Quickshell.execDetached(verb === "suspend"
                                // A virtual machine would not wake up again.
                                ? ["sh", "-c", "systemd-detect-virt -q --vm || systemctl suspend"] : ["systemctl", verb]);
                            armed = !armed;
                            keys.forceActiveFocus();
                        }
                        Timer { running: power.armed; interval: 4000; onTriggered: power.armed = false }
                    }
                    PowerButton { glyph: "\u{f04b2}"; label: "suspender"; verb: "suspend" }
                    PowerButton { glyph: "\u{f0453}"; label: "reiniciar"; verb: "reboot" }
                    PowerButton { glyph: "\u{f0425}"; label: "desligar"; verb: "poweroff" }
                }
            }

            BootIntro {
                id: bootIntro
                anchors.fill: parent
                Component.onCompleted: active = root.intro
                onLeaving: if (win.primary) root.arrive()
                Connections {
                    target: root
                    function onIntroChanged() { if (root.intro) bootIntro.active = true; }
                    function onSkipIntro() { bootIntro.skip(); }
                }
            }
        }
    }
}
