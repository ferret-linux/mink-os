# shellcheck shell=bash
# /usr/share/ferret/ferret.bash
# Lines configured by Ferret Project
# Do not edit — use ~/.bashrc to override, or set values in
# /etc/bash-ferret-overrides
#
# To disable EVERYTHING:  export FERRET_DISABLE_ALL=1
#
# All possible values:
#   export DISABLE_STARSHIP=1
#   export DISABLE_ZOXIDE=1
#   export DISABLE_EZA_ALIASES=1
#   export DISABLE_ZOXIDE_CD=1
#   export DISABLE_FD_ALIAS=1
#   export DISABLE_FERRET_ALIASES=1
#   export DISABLE_MODERN_CLI_SUGGESTIONS=1
#   export DISABLE_HOMEBREW=1
#   export DISABLE_FERRET_BASH_HISTORY=1
#   export DISABLE_FERRET_BASH_KEYBINDINGS=1
#   export DISABLE_FERRET_BASH_DIR_NAV=1
#   export DISABLE_FERRET_BASH_COMPLETION=1

# Bash, interactive, and only once
[[ -n $BASH_VERSION ]] || return 0
[[ $- == *i* ]] || return 0
[[ -z $__ferret_loaded ]] || return 0
__ferret_loaded=1

# ---- Load user overrides ----
# shellcheck source=/dev/null
[[ -f /etc/bash-ferret-overrides ]] && source /etc/bash-ferret-overrides

# ---- Master bypass ----
[[ -z $FERRET_DISABLE_ALL ]] || return 0

# ---- Homebrew (first, so the tools below are found) ----
if [[ -x /home/linuxbrew/.linuxbrew/bin/brew && -z $DISABLE_HOMEBREW ]]; then
  __ferret_init=$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash) && eval "$__ferret_init"
fi

# ---- History ----
if [[ -z $DISABLE_FERRET_BASH_HISTORY ]]; then
  HISTFILE=~/.bash_history
  HISTSIZE=10000
  HISTFILESIZE=10000
  HISTCONTROL=ignoreboth
  shopt -s histappend
fi

# ---- Keybindings ----
[[ -z $DISABLE_FERRET_BASH_KEYBINDINGS ]] && set -o emacs

# ---- Directory navigation ----
[[ -z $DISABLE_FERRET_BASH_DIR_NAV ]] && shopt -s autocd

# ---- Completion ----
if [[ -z $DISABLE_FERRET_BASH_COMPLETION && -z $BASH_COMPLETION_VERSINFO &&
      -r /usr/share/bash-completion/bash_completion ]] && ! shopt -oq posix; then
  # shellcheck source=/dev/null
  source /usr/share/bash-completion/bash_completion
fi

# ---- Modern CLI suggestions ----
# Bash has no preexec hook, so the tip appears after the command runs
__ferret_tip() {
  local num cmd next better last
  last=$(HISTTIMEFORMAT='' history 1)
  read -r num cmd next _ <<< "$last"

  # Skip the first prompt (old history) and repeated entries
  if [[ -z ${__ferret_last+x} || $num == "$__ferret_last" ]]; then
    __ferret_last=$num
    return
  fi
  __ferret_last=$num
  [[ $cmd == sudo ]] && cmd=$next

  case $cmd in
    rm)   better=trash ;;
    cat)  better=bat ;;
    grep) better=rg ;;
    find) better=fd ;;
    *)    return ;;
  esac

  command -v "$better" >/dev/null 2>&1 || return
  [[ " $__ferret_seen " == *" $cmd "* ]] && return
  __ferret_seen+=" $cmd"
  printf '\e[34m[ferret]\e[0m Tip: try %s instead of %s\n' "'$better'" "'$cmd'"
}

# ---- Prompt hook: tips, then history sharing ----
__ferret_prompt() {
  local rc=$? last
  [[ -z $DISABLE_MODERN_CLI_SUGGESTIONS ]] && __ferret_tip
  if [[ -z $DISABLE_FERRET_BASH_HISTORY ]]; then
    history -a
    history -n
    # Don't treat another session's command as this one's
    last=$(HISTTIMEFORMAT='' history 1)
    read -r __ferret_last _ <<< "$last"
  fi
  return "$rc"
}
PROMPT_COMMAND="__ferret_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}"

# ---- Prompt ----
if [[ -z $DISABLE_STARSHIP ]] && command -v starship >/dev/null 2>&1; then
  __ferret_init=$(starship init bash) && eval "$__ferret_init"
fi

# ---- Directory jumping (after other prompt hooks) ----
if [[ -z $DISABLE_ZOXIDE ]] && command -v zoxide >/dev/null 2>&1; then
  __ferret_init=$(zoxide init bash) && eval "$__ferret_init"
fi

# ---- CLI aliases ----
if [[ -z $DISABLE_EZA_ALIASES ]] && command -v eza >/dev/null 2>&1; then
  alias ll='eza --all -l --icons --color=always'
  alias ls='eza --icons --color=always'
  alias lstree='eza --tree --color=always --icons'
  alias lstree-all='eza --all --tree --color=always --icons'
fi

if [[ -z $DISABLE_ZOXIDE_CD ]] && declare -F z >/dev/null; then
  alias cd='z'
fi

if [[ -z $DISABLE_FD_ALIAS ]] && command -v fd >/dev/null 2>&1; then
  alias find='fd'
fi

# ---- Ferret aliases ----
if [[ -z $DISABLE_FERRET_ALIASES ]]; then
  alias top='btop'
  alias vim='nvim'
  alias upgrade='topgrade'
fi