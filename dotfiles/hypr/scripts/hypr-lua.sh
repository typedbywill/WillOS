#!/usr/bin/env bash
# ==============================================================================
# Helper compartilhado (source) para os scripts do WillOS.
#
# O Hyprland 0.57+ removeu o formato antigo do `hyprctl dispatch <nome> <args>`
# e o `hyprctl keyword`: dispatch agora recebe uma expressão Lua (hl.dsp.*) e
# opções são alteradas com `hyprctl eval 'hl.config({...})'`.
#
# Uso:
#   source "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/hypr-lua.sh"
#   hypr_dispatch workspace 3
#   hypr_dispatch movetoworkspacesilent "3,address:0xabc"
#   hyprctl --batch "dispatch $(hypr_lua moveworkspacetomonitor 3 DP-1)"
# ==============================================================================

# Converte um valor shell em string Lua entre aspas duplas.
hypr_lua_quote() {
    local s="$1"
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    printf '"%s"' "$s"
}

# Imprime a expressão Lua equivalente a um dispatcher no formato antigo.
hypr_lua() {
    local name="$1"
    shift
    local arg="$*"

    case "$name" in
        workspace)
            printf 'hl.dsp.focus({ workspace = %s })' "$(hypr_lua_quote "$arg")"
            ;;
        focusmonitor)
            printf 'hl.dsp.focus({ monitor = %s })' "$(hypr_lua_quote "$arg")"
            ;;
        focuswindow)
            printf 'hl.dsp.focus({ window = %s })' "$(hypr_lua_quote "$arg")"
            ;;
        togglespecialworkspace)
            printf 'hl.dsp.workspace.toggle_special(%s)' "$(hypr_lua_quote "$arg")"
            ;;
        movetoworkspace | movetoworkspacesilent)
            # Formato antigo: "WORKSPACE" ou "WORKSPACE,JANELA" (ex.: 3,address:0xabc)
            local ws="${arg%%,*}" win="" follow="true"
            [[ "$arg" == *,* ]] && win="${arg#*,}"
            [ "$name" = "movetoworkspacesilent" ] && follow="false"
            if [ -n "$win" ]; then
                printf 'hl.dsp.window.move({ workspace = %s, window = %s, follow = %s })' \
                    "$(hypr_lua_quote "$ws")" "$(hypr_lua_quote "$win")" "$follow"
            else
                printf 'hl.dsp.window.move({ workspace = %s, follow = %s })' \
                    "$(hypr_lua_quote "$ws")" "$follow"
            fi
            ;;
        moveworkspacetomonitor)
            printf 'hl.dsp.workspace.move({ workspace = %s, monitor = %s })' \
                "$(hypr_lua_quote "$1")" "$(hypr_lua_quote "$2")"
            ;;
        dpms)
            local action="toggle"
            case "$arg" in
                on) action="enable" ;;
                off) action="disable" ;;
            esac
            printf 'hl.dsp.dpms({ action = "%s" })' "$action"
            ;;
        *)
            echo "hypr_lua: dispatcher não suportado: $name" >&2
            return 1
            ;;
    esac
}

# Executa um dispatcher no formato antigo via a API Lua. Retorna erro quando o
# Hyprland não responde "ok" (o hyprctl sempre sai com 0, mesmo em falhas).
hypr_dispatch() {
    local expr out
    expr=$(hypr_lua "$@") || return 1
    out=$(hyprctl dispatch "$expr" 2>&1)
    printf '%s\n' "$out"
    [ "$out" = "ok" ]
}

# Substitui `hyprctl keyword monitor "NOME,MODO,POS,ESCALA"`.
hypr_set_monitor() {
    local IFS=','
    # shellcheck disable=SC2206
    local p=($1)
    hyprctl eval "hl.monitor({ output = $(hypr_lua_quote "${p[0]}"), mode = $(hypr_lua_quote "${p[1]:-preferred}"), position = $(hypr_lua_quote "${p[2]:-auto}"), scale = $(hypr_lua_quote "${p[3]:-1}") })"
}
