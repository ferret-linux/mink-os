# /usr/share/fish/vendor_conf.d/ferret.fish
# Lines configured by Ferret Project
# Do not edit — override via /etc/fish-ferret-overrides,
# ~/.config/fish/conf.d/*.fish, universal variables or config.fish
#
# To disable EVERYTHING and use stock fish:
#   set -Ux FERRET_DISABLE_ALL 1
# (or create an empty ~/.config/fish/conf.d/ferret.fish)
#
# To disable individual features, add lines to /etc/fish-ferret-overrides.
# Note: ~/.config/fish/config.fish runs AFTER this file, so DISABLE_*
# variables set there have no effect.
# All possible values:
#   set -gx DISABLE_STARSHIP 1
#   set -gx DISABLE_ZOXIDE 1
#   set -gx DISABLE_EZA_ALIASES 1
#   set -gx DISABLE_ZOXIDE_CD 1
#   set -gx DISABLE_FD_ALIAS 1
#   set -gx DISABLE_FERRET_ALIASES 1
#   set -gx DISABLE_MODERN_CLI_SUGGESTIONS 1
#   set -gx DISABLE_ZSH_AUTOSUGGESTIONS 1
#   set -gx DISABLE_HOMEBREW 1
#   set -gx DISABLE_FERRET_ZSH_HISTORY 1
#
# Built into fish, so nothing to configure here: history size, dedup and
# ignore-space, emacs keybindings, completion, syntax highlighting,
# directory history (prevd/nextd/cdh), implicit cd (with "dir/" or "./dir"),
# and no command auto-correction.

# Vendor snippets also run for scripts; only configure interactive shells
status is-interactive; or return

# ---- Load user overrides ----
test -f /etc/fish-ferret-overrides; and source /etc/fish-ferret-overrides

# ---- Master bypass ----
test -n "$FERRET_DISABLE_ALL"; and return

# ---- Homebrew (first, so the tools below are found) ----
if test -x /home/linuxbrew/.linuxbrew/bin/brew; and test -z "$DISABLE_HOMEBREW"
    /home/linuxbrew/.linuxbrew/bin/brew shellenv fish | source
end

# ---- History: share between running sessions ----
if test -z "$DISABLE_FERRET_ZSH_HISTORY"
    function __ferret_history_merge --on-event fish_prompt
        test -z "$fish_private_mode"; and history merge
    end
end

# ---- Autosuggestions ----
if test -n "$DISABLE_ZSH_AUTOSUGGESTIONS"
    set -g fish_autosuggestion_enabled 0
end

# ---- Prompt ----
if command -q starship; and test -z "$DISABLE_STARSHIP"
    and not test -f $__fish_config_dir/functions/fish_prompt.fish
    starship init fish | source
end

# ---- Directory jumping ----
if command -q zoxide; and test -z "$DISABLE_ZOXIDE"
    zoxide init fish | source
end

# Define an alias unless the user has their own function of that name
function __ferret_alias
    test -f $__fish_config_dir/functions/$argv[1].fish
    or alias $argv[1] $argv[2]
end

# ---- CLI aliases ----
if command -q eza; and test -z "$DISABLE_EZA_ALIASES"
    __ferret_alias ll 'eza --all -l --icons --color=always'
    __ferret_alias ls 'eza --icons --color=always'
    __ferret_alias lstree 'eza --tree --color=always --icons'
    __ferret_alias lstree-all 'eza --all --tree --color=always --icons'
end

if functions -q z; and test -z "$DISABLE_ZOXIDE_CD"
    __ferret_alias cd z
end

# An abbreviation, not an alias: a "find" function would also break
# fish functions and plugins that rely on real find syntax
if command -q fd; and test -z "$DISABLE_FD_ALIAS"
    abbr --add find fd
end

# ---- Ferret aliases ----
if test -z "$DISABLE_FERRET_ALIASES"
    __ferret_alias top btop
    __ferret_alias vim nvim
    __ferret_alias upgrade topgrade
end

functions -e __ferret_alias

# ---- Modern CLI suggestions ----
if test -z "$DISABLE_MODERN_CLI_SUGGESTIONS"
    function __ferret_suggest --on-event fish_preexec
        set -l words (string match -ra '\S+' -- $argv[1])
        set -l cmd $words[1]
        test "$cmd" = sudo; and set cmd $words[2]

        set -l better
        switch "$cmd"
            case rm
                set better trash
            case cat
                set better bat
            case grep
                set better rg
            case find
                set better fd
            case '*'
                return
        end

        command -q $better; or return
        contains -- $cmd $__ferret_seen; and return
        set -g -a __ferret_seen $cmd

        echo (set_color blue)"[ferret]"(set_color normal)" Tip: try '$better' instead of '$cmd'"
    end
end
