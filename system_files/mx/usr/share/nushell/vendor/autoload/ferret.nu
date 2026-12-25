# /usr/share/nushell/vendor/autoload/ferret.nu
# Lines configured by Ferret Project
# Do not edit: override in ~/.config/nushell/autoload/*.nu (loads after this)
#
# To disable features, set in config.nu or /etc/nushell-ferret-overrides.nu:
#   $env.FERRET_DISABLE_ALL = 1
#   $env.DISABLE_STARSHIP = 1
#   $env.DISABLE_ZOXIDE = 1
#   $env.DISABLE_ZOXIDE_CD = 1
#   $env.DISABLE_EZA_ALIASES = 1
#   $env.DISABLE_FERRET_ALIASES = 1
#   $env.DISABLE_MODERN_CLI_SUGGESTIONS = 1
#   $env.DISABLE_ZSH_AUTOSUGGESTIONS = 1
#   $env.DISABLE_HOMEBREW = 1
#
# History sharing, ignore-space, emacs keys, completion and highlighting are
# already Nushell defaults. Built-in "ls" and "find" are left alone because
# they return structured data.

# ---- Admin overrides ----
const ferret_overrides = if ("/etc/nushell-ferret-overrides.nu" | path exists) {
    "/etc/nushell-ferret-overrides.nu"
} else {
    "/dev/null"
}
source $ferret_overrides

def ferret-off [name: string] {
    (($env.FERRET_DISABLE_ALL? | default "") != "") or ($name in $env and ($env | get $name) != "")
}

def ferret-use [tool: string, toggle: string] {
    (not (ferret-off $toggle)) and (which $"^($tool)" | is-not-empty)
}

# ---- Homebrew ----
if (not (ferret-off DISABLE_HOMEBREW)) and ("/home/linuxbrew/.linuxbrew/bin/brew" | path exists) {
    $env.HOMEBREW_PREFIX = "/home/linuxbrew/.linuxbrew"
    $env.PATH = ($env.PATH
        | prepend ["/home/linuxbrew/.linuxbrew/bin" "/home/linuxbrew/.linuxbrew/sbin"]
        | uniq)
}

# ---- Autosuggestions ----
if ($env.DISABLE_ZSH_AUTOSUGGESTIONS? | default "") != "" {
    $env.config.show_hints = false
}

# ---- Prompt (Starship) ----
if (ferret-use starship DISABLE_STARSHIP) {
    $env.STARSHIP_SHELL = "nu"
    $env.STARSHIP_SESSION_KEY = (random chars --length 16)
    $env.PROMPT_INDICATOR = ""
    $env.PROMPT_INDICATOR_VI_INSERT = ""
    $env.PROMPT_INDICATOR_VI_NORMAL = ""
    $env.PROMPT_MULTILINE_INDICATOR = (^starship prompt --continuation)
    $env.config.render_right_prompt_on_last_line = true
    $env.PROMPT_COMMAND = {||
        let duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        (^starship prompt --cmd-duration $duration $"--status=($env.LAST_EXIT_CODE)"
            --terminal-width (term size).columns)
    }
    $env.PROMPT_COMMAND_RIGHT = {||
        let duration = if $env.CMD_DURATION_MS == "0823" { 0 } else { $env.CMD_DURATION_MS }
        (^starship prompt --right --cmd-duration $duration $"--status=($env.LAST_EXIT_CODE)"
            --terminal-width (term size).columns)
    }
}

# ---- Directory jumping (zoxide) ----
# Record every directory change so zoxide can learn it
if (ferret-use zoxide DISABLE_ZOXIDE) {
    # Nushell starts without a PWD hook list, so there is no column to append to
    let folder_hooks = ($env.config.hooks.env_change? | default {})
    $env.config.hooks.env_change = ($folder_hooks | merge {
        PWD: ($folder_hooks.PWD? | default [] | append {|_, dir| ^zoxide add -- $dir })
    })
}

# Real directories work like cd; anything else is looked up in zoxide
def --env --wrapped z [...rest: directory] {
    let arg = ($rest | append "~" | first)
    let literal = ($rest | length) <= 1 and ($arg == "-" or ($arg | path expand | path type) == "dir")

    if $literal or not (ferret-use zoxide DISABLE_ZOXIDE) {
        cd $arg
    } else {
        cd (^zoxide query --exclude $env.PWD -- ...$rest | str trim --right --char "\n")
    }
}

def --env --wrapped zi [...rest: string] {
    cd (^zoxide query --interactive -- ...$rest | str trim --right --char "\n")
}

# Must be defined before the alias, so "cd" inside it is the built-in
def --env --wrapped ferret-cd [...rest: directory] {
    if (ferret-off DISABLE_ZOXIDE_CD) {
        cd ($rest | append "~" | first)
    } else {
        z ...$rest
    }
}
alias cd = ferret-cd

# ---- CLI commands (checked when run) ----
def --wrapped ll [...args: string] {
    if (ferret-use eza DISABLE_EZA_ALIASES) {
        ^eza --all -l --icons --color=always ...$args
    } else {
        ls -la ...($args | into glob)
    }
}
def --wrapped lstree [...args: string] { ^eza --tree --color=always --icons ...$args }
def --wrapped lstree-all [...args: string] { ^eza --all --tree --color=always --icons ...$args }

def --wrapped top [...args: string] {
    if (ferret-use btop DISABLE_FERRET_ALIASES) { ^btop ...$args } else { ^top ...$args }
}
def --wrapped vim [...args: string] {
    if (ferret-use nvim DISABLE_FERRET_ALIASES) { ^nvim ...$args } else { ^vim ...$args }
}
def --wrapped upgrade [...args: string] { ^topgrade ...$args }

# ---- Modern CLI suggestions ----
if not (ferret-off DISABLE_MODERN_CLI_SUGGESTIONS) {
    $env.config.hooks.pre_execution = ($env.config.hooks.pre_execution? | default [] | append {||
        let words = (commandline | str trim | split row --regex '\s+')
        let first = ($words | append "" | first)
        let cmd = if $first == "sudo" { $words | skip 1 | append "" | first } else { $first }
        let better = match $cmd {
            "rm" => "rm --trash"
            "cat" => "bat"
            "grep" => "rg"
            _ => null
        }
        let seen = ($env.FERRET_SEEN? | default [])

        if $better != null and $cmd not-in $seen and (which ($better | split row " " | first) | is-not-empty) {
            print $"(ansi blue)[ferret](ansi reset) Tip: try '($better)' instead of '($cmd)'"
            $env.FERRET_SEEN = ($seen | append $cmd)
        }
    })
}
