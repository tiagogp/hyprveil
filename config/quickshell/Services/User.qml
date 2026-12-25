// Who is using the computer: photo, name and machine, for every surface that
// greets them (panel, session, lock). The photo is ~/.face, the file display
// managers already read, or the one GNOME keeps in AccountsService.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string login: Quickshell.env("USER") || ""
    property string name: login
    property string host: ""
    property string photo: ""
    property string error: ""
    // Same path, new picture: the image cache needs a different URL.
    property int revision: 0

    function refresh(): void { probe.running = true; }
    function setPhoto(path: string): void {
        if (writer.running) return;
        root.error = "";
        writer.command = ["sh", "-c",
            'set -e; t=$(mktemp "$HOME/.face.XXXXXX"); trap \'rm -f "$t"\' EXIT; ' +
            'if command -v magick >/dev/null; then magick "$1[0]" -auto-orient -resize 512x512^ -gravity center -extent 512x512 "png:$t"; ' +
            'else cp -- "$1" "$t"; fi; ' +
            '[ ! -e "$HOME/.face" ] || [ -e "$HOME/.face.hyprveil-original" ] || cp -a "$HOME/.face" "$HOME/.face.hyprveil-original"; ' +
            'chmod 644 "$t"; mv -f "$t" "$HOME/.face"; ' +
            '"$HOME/.config/hypr/scripts/login-sync.sh" || true',
            "photo", path];
        writer.running = true;
    }

    Component.onCompleted: refresh()

    Process {
        id: probe
        command: ["sh", "-c", 'getent passwd "$USER" | cut -d: -f5 | cut -d, -f1; uname -n; ' +
            'for f in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do ' +
            '[ -f "$f" ] && [ -r "$f" ] && { printf "%s\\n" "$f"; exit; }; done; echo']
        stdout: StdioCollector {
            onStreamFinished: {
                const [name, host, photo] = text.split("\n");
                root.name = name || root.login;
                root.host = host ?? "";
                root.revision++;
                root.photo = photo ?? "";
            }
        }
    }
    Process {
        id: writer
        onExited: code => {
            if (code !== 0) root.error = "Não foi possível usar esta imagem.";
            root.refresh();
        }
    }
}
