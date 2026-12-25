// The keybind scheme, read back out of the file that defines it.
//
// keybindings.conf is the only source of truth. Nothing here restates a bind,
// so a cheatsheet cannot drift from the config the way a hand-written table in
// the README does — rebinding a key changes what the modal shows, with no
// second place to remember to edit.
//
// `##!` opens a section (the end-4 convention this scheme was ported from). Binds
// that say the same thing, once per digit, per arrow or per spare key, become one
// row.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string path: Quickshell.env("HOME") + "/.config/hypr/keybindings.conf"

    // [ { title, binds: [ { combos: [ [key, ...], ... ], desc, search } ] } ]
    property var sections: []
    property bool failed: false

    // Forces a re-read. The modal calls this on opening: the file is edited by
    // hand between openings, and watchChanges only covers the case where the
    // shell happened to be watching a path that already existed.
    function refresh() {
        file.reload();
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.failed = false;
            root.sections = root._parse(text());
        }
        onLoadFailed: {
            root.failed = true;
            root.sections = [];
        }
    }

    // Accent-insensitive, so "audio" finds "áudio".
    function fold(text) { return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase(); }

    // ------------------------------------------------------------------
    // Parsing
    // ------------------------------------------------------------------

    function _parse(text) {
        const vars = {};
        const sections = [];
        let section = null;

        for (const raw of text.split("\n")) {
            const line = raw.trim();

            if (line.startsWith("##!")) {
                section = { title: _sectionTitle(line.slice(3)), binds: [] };
                sections.push(section);
                continue;
            }
            if (line === "" || line.startsWith("#"))
                continue;

            const eq = line.indexOf("=");
            if (eq === -1)
                continue;

            const lhs = line.slice(0, eq).trim();
            const rhs = line.slice(eq + 1).trim();

            // `$terminal = kitty` and friends. Collected before the binds that
            // use them, so a bind can be shown as the command it actually runs.
            if (lhs.startsWith("$")) {
                vars[lhs] = rhs;
                continue;
            }

            // bind, bindl, binde, bindm, bindr, bindel — the flags change when
            // a bind fires, not what it does, so they do not reach the display.
            if (!/^bind[lermdointsp]*$/.test(lhs))
                continue;

            if (section === null) {
                section = { title: "Outros", binds: [] };
                sections.push(section);
            }

            // Split into at most four fields: an exec command may contain
            // commas of its own, and they belong to the command.
            const parts = rhs.split(",");
            const mods = (parts[0] || "").trim();
            const key = (parts[1] || "").trim();
            const dispatcher = (parts[2] || "").trim();
            const args = parts.slice(3).join(",").trim();

            section.binds.push({
                mods: mods,
                dispatcher: dispatcher,
                digit: /^[0-9]$/.test(key),
                arrow: /^(left|right|up|down)$/.test(key),
                keys: _combo(mods, key),
                desc: _describe(dispatcher, args, vars)
            });
        }

        for (const s of sections) {
            s.binds = _collapse(s.binds);
            for (const b of s.binds)
                b.search = fold(s.title + " " + b.combos.map(keys => keys.join(" ")).join(" ") + " " + b.desc);
        }

        return sections.filter(s => s.binds.length > 0);
    }

    // "Utilities (end-4 cluster: screenshot / OCR / …)" is a note to whoever
    // edits the file, not a heading. Everything from the first aside on is the
    // note.
    function _sectionTitle(raw) {
        const t = raw.trim();
        let cut = t.length;
        for (const mark of [" (", " —", " -", ":"]) {
            const at = t.indexOf(mark);
            if (at !== -1 && at < cut)
                cut = at;
        }
        return t.slice(0, cut);
    }

    // ------------------------------------------------------------------
    // Keys
    // ------------------------------------------------------------------

    readonly property var _modNames: ({
        "$mod": "Super", "SUPER": "Super", "CTRL": "Ctrl",
        "SHIFT": "Shift", "ALT": "Alt"
    })

    readonly property var _keyNames: ({
        "Return": "Enter", "Space": "Espaço", "Escape": "Esc", "Print": "PrtSc", "Delete": "Del",
        "SUPER_L": "Super", "GRAVE": "`",
        "minus": "-", "equal": "=", "slash": "/", "Period": ".",
        "semicolon": ";", "apostrophe": "'",
        "bracketleft": "[", "bracketright": "]",
        "left": "←", "right": "→", "up": "↑", "down": "↓",
        "mouse:272": "Clique esquerdo", "mouse:273": "Clique direito",
        "mouse_down": "Roda ↓", "mouse_up": "Roda ↑",
        "XF86AudioPlay": "Tocar/Pausar", "XF86AudioNext": "Próxima faixa",
        "XF86AudioPrev": "Faixa anterior", "XF86AudioMute": "Mudo",
        "XF86AudioRaiseVolume": "Vol +", "XF86AudioLowerVolume": "Vol −",
        "XF86MonBrightnessUp": "Brilho +", "XF86MonBrightnessDown": "Brilho −"
    })

    function _combo(mods, key) {
        const out = [];
        for (const m of mods.split(/\s+/))
            if (m !== "")
                out.push(root._modNames[m] || m);
        if (key !== "") {
            const label = root._keyNames[key] || key.replace(/^XF86/, "");
            // `bindr = $mod, SUPER_L` is the tap-Super-alone launcher: the
            // modifier IS the key, and drawing it twice reads as a chord that
            // cannot be pressed.
            if (out.indexOf(label) === -1)
                out.push(label);
        }
        return out;
    }

    // Runs of per-digit binds are one idea written ten times, the four arrows one
    // idea written four times, and a spare key for an action is not another
    // action. One row each keeps them from burying the binds around them.
    function _collapse(binds) {
        const out = [];
        const add = (keys, desc) => {
            const row = out.find(b => b.desc === desc);
            if (row) row.combos.push(keys);
            else out.push({ combos: [keys], desc: desc });
        };
        let i = 0;
        while (i < binds.length) {
            const first = binds[i];
            let j = i;
            while (j + 1 < binds.length && (first.digit && binds[j + 1].digit || first.arrow && binds[j + 1].arrow)
                   && binds[j + 1].mods === first.mods
                   && binds[j + 1].dispatcher === first.dispatcher)
                j++;

            const run = binds.slice(i, j + 1);
            const keys = first.keys.slice(0, -1);
            const lasts = run.map(b => b.keys[b.keys.length - 1]);
            if (first.digit && run.length > 2) {
                keys.push(lasts[0] + " – " + lasts[lasts.length - 1]);
                add(keys, _rangeDesc(first.dispatcher));
            } else if (first.arrow && run.length === 4) {
                add(keys.concat(lasts), first.dispatcher === "movefocus"
                    ? "Focar a janela ao lado" : "Mover a janela no encaixe");
            } else {
                for (const b of run)
                    add(b.keys, b.desc);
            }
            i = j + 1;
        }
        return out;
    }

    function _rangeDesc(dispatcher) {
        switch (dispatcher) {
        case "workspace":             return "Ir para a área 1–10";
        case "movetoworkspace":       return "Levar a janela para a área 1–10";
        case "movetoworkspacesilent": return "Mandar a janela para a área 1–10 sem sair daqui";
        }
        return dispatcher + " 1–10";
    }

    // ------------------------------------------------------------------
    // Actions
    // ------------------------------------------------------------------

    readonly property var _dirs: ({ l: "à esquerda", r: "à direita", u: "acima", d: "abaixo" })

    function _describe(dispatcher, args, vars) {
        if (dispatcher === "exec")
            return _execDescribe(args, vars);

        if (dispatcher === "layoutmsg") {
            const splitAction = args.match(/^(togglesplit|splitratio)(?:\s+(.+))?$/);
            if (splitAction) {
                dispatcher = splitAction[1];
                args = splitAction[2] || "";
            }
        }

        switch (dispatcher) {
        case "killactive":     return "Fechar a janela em foco";
        case "exit":           return "Sair do Hyprland";
        case "togglefloating": return "Soltar ou encaixar a janela";
        case "fullscreen":     return args === "1" ? "Maximizar, mantendo a barra"
                                                   : "Tela cheia";
        case "pin":            return "Manter a janela em todas as áreas";
        case "pseudo":         return "Encaixar mantendo o tamanho da janela";
        case "togglesplit":    return "Virar a divisão";
        case "splitratio":     return args.startsWith("-") ? "Mover a divisão para a esquerda ou para cima"
                                                           : "Mover a divisão para a direita ou para baixo";
        case "movefocus":      return "Focar a janela " + (root._dirs[args] || args);
        case "movewindow":     return root._dirs[args]
                                    ? "Mover a janela " + root._dirs[args]
                                    : "Arrastar para mover janela solta";
        case "resizewindow":   return "Arrastar para redimensionar janela solta";
        case "workspace":      return _workspace(args);
        case "movetoworkspace":
            return "Levar a janela para " + _target(args);
        case "movetoworkspacesilent":
            return "Mandar a janela para " + _target(args) + " sem sair daqui";
        case "togglespecialworkspace":
            return "Mostrar ou esconder a área " + args;
        case "focusmonitor":
            return args === "+1" ? "Ir para o próximo monitor"
                 : args === "-1" ? "Ir para o monitor anterior"
                 : "Ir para o monitor " + args;
        }

        return args === "" ? dispatcher : dispatcher + " " + args;
    }

    function _workspace(args) {
        const rel = args.match(/^([re])([+-])(\d+)$/);
        if (rel) {
            const forward = rel[2] === "+";
            return (forward ? "Próxima área" : "Área anterior")
                 + (rel[1] === "e" ? ", criando se não existir" : "");
        }
        return "Ir para " + _target(args);
    }

    function _target(args) {
        if (args.startsWith("special:"))
            return "a área " + args.slice(8);
        return "a área " + args;
    }

    // $terminal, $fileManager, $browser, and $editor are defined in apps.conf,
    // not here (see the comment at the top of keybindings.conf), so they never
    // reach `vars` and would otherwise show up in the modal as the literal,
    // unsubstituted variable name. Matching the variable name itself is the
    // one place these four need special-casing.
    function _execDescribe(args, vars) {
        const term = args.match(/^\$terminal(?:\s+-e\s+(.+))?$/);
        if (term)
            return term[1] ? "Abrir " + term[1] + " no terminal" : "Abrir terminal";
        if (args === "$fileManager") return "Abrir arquivos";
        if (args === "$browser")     return "Abrir navegador";
        if (args === "$editor")      return "Abrir editor";
        if (args === "$launcher")    return "Buscar aplicativos, janelas e ações";
        if (args === "$locker")      return "Bloquear a tela";
        if (args === "$powermenu")   return "Abrir menu de energia";

        const cmd = root._command(args, vars);
        for (const rule of root._execRules)
            if (rule.re.test(cmd))
                return rule.desc;

        // No rule recognizes it: fall back to the command itself rather than
        // a guess, so a newly added bind is still legible, just less tidy.
        return cmd;
    }

    // Matched against the command after variable substitution, in order —
    // first match wins, which is why the more specific screenshot/OCR combo
    // is listed ahead of the plain region-grab it also contains as a
    // substring. Each entry describes one exec bind in keybindings.conf; a
    // bind added there without a matching rule here just shows its raw
    // command (see _execDescribe), so this list can lag without breaking
    // anything.
    readonly property var _execRules: [
        { re: /tesseract/,               desc: "Selecionar uma região e copiar o texto (OCR)" },
        { re: /grim -g.*slurp/,          desc: "Copiar imagem de uma região" },
        { re: /Screenshots.*grim/,       desc: "Salvar e copiar imagem da tela inteira" },
        { re: /^grim - \| wl-copy$/,     desc: "Copiar imagem da tela inteira" },
        { re: /rofi -show drun/,         desc: "Abrir aplicativos pelo Rofi" },
        { re: /rofi -show window/,       desc: "Trocar de janela" },
        { re: /overview toggle/,         desc: "Visão geral das janelas" },
        { re: /preferences toggle/,      desc: "Abrir os ajustes" },
        { re: /session toggle/,          desc: "Menu de sessão: bloquear, sair, desligar" },
        { re: /launcher toggle/,         desc: "Buscar aplicativos, janelas e ações" },
        { re: /cheatsheet toggle/,       desc: "Mostrar estes atalhos" },
        { re: /hyprpicker/,              desc: "Capturar uma cor da tela" },
        { re: /record\.sh/,              desc: "Iniciar ou parar gravação da tela" },
        { re: /cliphist list/,           desc: "Histórico da área de transferência" },
        { re: /rofimoji/,                desc: "Escolher emoji" },
        { re: /notification-daemon\.sh toggle/, desc: "Abrir as configurações rápidas" },
        { re: /wallpaper\.sh pick/,      desc: "Escolher papel de parede" },
        { re: /zoom\.sh -/,              desc: "Diminuir zoom" },
        { re: /zoom\.sh/,                desc: "Aumentar zoom" },
        { re: /playerctl play-pause/,    desc: "Tocar ou pausar" },
        { re: /playerctl next/,          desc: "Próxima faixa" },
        { re: /playerctl previous/,      desc: "Faixa anterior" },
        { re: /osd-action\.sh microphone-mute/, desc: "Ligar ou desligar microfone" },
        { re: /osd-action\.sh volume-mute/,     desc: "Ligar ou desligar som" },
        { re: /osd-action\.sh volume-up/,       desc: "Aumentar volume" },
        { re: /osd-action\.sh volume-down/,     desc: "Diminuir volume" },
        { re: /osd-action\.sh brightness-up/,   desc: "Aumentar brilho" },
        { re: /osd-action\.sh brightness-down/, desc: "Diminuir brilho" },
        { re: /hyprctl kill/,            desc: "Forçar o fechamento de uma janela" },
        { re: /suspend\.sh|systemctl suspend/, desc: "Suspender" }
    ]

    // The command as it will actually run, not a label invented for it. A
    // hand-written description is a second source of truth that goes stale the
    // first time the command changes and nobody remembers this file exists.
    function _command(args, vars) {
        let cmd = args;
        for (const name in vars)
            cmd = cmd.split(name).join(vars[name]);
        // Script paths are all under the same two config dirs; the directory is
        // the same on every row and so carries no information.
        cmd = cmd.replace(/~\/\.config\/[A-Za-z0-9._-]+\/(scripts\/)?/g, "");
        return cmd.replace(/\s+/g, " ").trim();
    }
}
