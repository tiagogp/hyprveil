# hyprveil zsh — installed to ~/.zshrc by scripts/04-install-fedora-theming.sh
# (zsh reads config from $HOME, not ~/.config, so the cp -r line doesn't cover it).
# Prompt styling lives in ~/.config/starship.toml.

# history: shared across terminals, no dupes, `<space>cmd` stays out of history
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt inc_append_history share_history hist_ignore_all_dups hist_ignore_space

# completion: menu selection, case-insensitive matching
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# keys: emacs-style line editing; Up/Down search history by what you've typed
bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char

alias ls='ls --color=auto'
alias ll='ls -lah --color=auto'
alias grep='grep --color=auto'
alias ip='ip -color=auto'

typeset -U path PATH
path+=("$HOME/.local/bin")

# Fedora plugin paths (dnf: zsh-autosuggestions zsh-syntax-highlighting)
if [ -f /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]; then
    source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
    ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#6e6e76'   # dimmed ghost text, palette gray
fi
# syntax highlighting must be sourced after every other plugin
[ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && \
    source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

if command -v starship >/dev/null; then
    eval "$(starship init zsh)"
else
    PROMPT=$'%F{8}╭─%f %F{yellow}%~%f\n%F{8}╰─%f %(?.%F{yellow}.%F{red})$%f '
fi
command -v fzf >/dev/null && eval "$(fzf --zsh)"
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"

# Pokémon splash on new shells. Persist the opt-in outside the managed config.
_hyprveil_pokemon_state="${XDG_STATE_HOME:-$HOME/.local/state}/hyprveil/pokemon-shell"
if [[ -z ${HYPRVEIL_POKEMON_SHELL+x} && -r "$_hyprveil_pokemon_state" ]]; then
    IFS= read -r HYPRVEIL_POKEMON_SHELL < "$_hyprveil_pokemon_state" || true
fi
unset _hyprveil_pokemon_state
HYPRVEIL_POKEMON_SHELL=${HYPRVEIL_POKEMON_SHELL:-false}
if [ "$HYPRVEIL_POKEMON_SHELL" = true ] && command -v pokemon-colorscripts >/dev/null; then
    pokemon-colorscripts --no-title -r
fi
