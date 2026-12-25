# Lines configured by Ferret Project
# Do not edit — use ~/.zshrc to override or disable via env vars

# To disable EVERYTHING and use plain/default zsh behavior:
# export FERRET_DISABLE_ALL=1

# To disable individual features create a file "/etc/zsh-ferret-overrides"
# And set values according to the feature you wanna disable.
# All Possible Values :
# export DISABLE_ZSH_SYNTAX_HIGHLIGHTING=1
# export DISABLE_STARSHIP=1
# export DISABLE_ZOXIDE=1
# export DISABLE_EZA_ALIASES=1
# export DISABLE_ZOXIDE_CD=1
# export DISABLE_FD_ALIAS=1
# export DISABLE_FERRET_ALIASES=1
# export DISABLE_MODERN_CLI_SUGGESTIONS=1
# export DISABLE_ZSH_AUTOSUGGESTIONS=1
# export DISABLE_HOMEBREW=1
# export DISABLE_FERRET_ZSH_HISTORY=1
# export DISABLE_FERRET_ZSH_KEYBINDINGS=1
# export DISABLE_FERRET_ZSH_DIR_NAV=1
# export DISABLE_FERRET_ZSH_CORRECTION=1
# export DISABLE_FERRET_ZSH_COMPLETION=1

# ---- Master bypass: skip everything, use stock zsh ----
if [[ -n "$FERRET_DISABLE_ALL" ]]; then
  return
fi

# ---- Load user overrides ----
[[ -f "/etc/zsh-ferret-overrides" ]] && source "/etc/zsh-ferret-overrides"

# The overrides can set the master bypass too
if [[ -n "$FERRET_DISABLE_ALL" ]]; then
  return
fi

# ---- History ----

if [[ -z "$DISABLE_FERRET_ZSH_HISTORY" ]]; then
  HISTFILE=~/.zsh_history
  HISTSIZE=10000
  SAVEHIST=10000

  setopt HIST_IGNORE_DUPS
  setopt HIST_IGNORE_SPACE
  setopt APPEND_HISTORY
  setopt SHARE_HISTORY
fi

# ---- Keybindings ----

if [[ -z "$DISABLE_FERRET_ZSH_KEYBINDINGS" ]]; then
  bindkey -e
fi

# ---- Directory Navigation ----

if [[ -z "$DISABLE_FERRET_ZSH_DIR_NAV" ]]; then
  setopt AUTO_CD
  setopt AUTO_PUSHD
  setopt PUSHD_IGNORE_DUPS
  setopt PUSHD_SILENT
fi

# ---- Correction ----

if [[ -z "$DISABLE_FERRET_ZSH_CORRECTION" ]]; then
  unsetopt CORRECT
fi

# ---- Completion ----

if [[ -z "$DISABLE_FERRET_ZSH_COMPLETION" ]]; then
  autoload -Uz compinit
  compinit
fi

# ---- Zsh plugins ----

if [[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
   [[ -z "$DISABLE_ZSH_AUTOSUGGESTIONS" ]]; then
  source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

if [[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
   [[ -z "$DISABLE_ZSH_SYNTAX_HIGHLIGHTING" ]]; then
  source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi

# ---- Prompt ----

if command -v starship >/dev/null 2>&1 &&
   [[ -z "$DISABLE_STARSHIP" ]]; then
  eval "$(starship init zsh)"
fi

# ---- Directory jumping ----

if command -v zoxide >/dev/null 2>&1 &&
   [[ -z "$DISABLE_ZOXIDE" ]]; then
  eval "$(zoxide init zsh)"
fi

# ---- CLI Aliases ----

if command -v eza >/dev/null 2>&1 &&
   [[ -z "$DISABLE_EZA_ALIASES" ]]; then
  alias ll='eza --all -l --icons --color=always'
  alias ls='eza --icons --color=always'
  alias lstree='eza --tree --color=always --icons'
  alias lstree-all='eza --all --tree --color=always --icons'
fi

if command -v zoxide >/dev/null 2>&1 &&
   [[ -z "$DISABLE_ZOXIDE_CD" ]]; then
  alias cd='z'
fi

if command -v fd >/dev/null 2>&1 &&
   [[ -z "$DISABLE_FD_ALIAS" ]]; then
  alias find='fd'
fi

# ---- Ferret Aliases ----

if [[ -z "$DISABLE_FERRET_ALIASES" ]]; then
  alias top='btop'
  alias vim='nvim'
  alias upgrade='topgrade'
fi

# ---- Homebrew ----

if [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]] &&
   [[ -z "$DISABLE_HOMEBREW" ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

# ---- Modern CLI suggestions ----

if [[ -o interactive ]] &&
   [[ -z "$DISABLE_MODERN_CLI_SUGGESTIONS" ]]; then

  autoload -Uz add-zsh-hook
  typeset -gA _ferret_seen

  _ferret_suggest() {
    print -P "%F{blue}[ferret]%f Tip: try '$2' instead of '$1'"
  }

  _ferret_preexec() {
    local words=(${(z)1})
    local cmd="${words[1]}"
    [[ "$cmd" == "sudo" ]] && cmd="${words[2]}"

    case "$cmd" in
      rm)   command -v trash >/dev/null 2>&1 && [[ -z ${_ferret_seen[rm]}   ]] && _ferret_suggest rm   trash      && _ferret_seen[rm]=1 ;;
      cat)  command -v bat   >/dev/null 2>&1 && [[ -z ${_ferret_seen[cat]}  ]] && _ferret_suggest cat  bat        && _ferret_seen[cat]=1 ;;
      grep) command -v rg    >/dev/null 2>&1 && [[ -z ${_ferret_seen[grep]} ]] && _ferret_suggest grep rg         && _ferret_seen[grep]=1 ;;
      find) command -v fd    >/dev/null 2>&1 && [[ -z ${_ferret_seen[find]} ]] && _ferret_suggest find fd         && _ferret_seen[find]=1 ;;
    esac
  }

  add-zsh-hook preexec _ferret_preexec
fi
