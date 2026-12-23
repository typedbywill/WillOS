#!/usr/bin/env bash
# ==============================================================================
#  rebuild: reconstrói o WillOS (git pull, nixos-rebuild, commit e push)
# ==============================================================================

set -eo pipefail

# Nunca executa o rebuild inteiro como root (via `sudo rebuild`), pois isso
# altera o dono de `.git/index` e trava o `git pull` sem agente SSH do usuário.
if [ "${EUID:-$(id -u)}" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
    exec sudo -u "$SUDO_USER" -- "${BASH_SOURCE[0]}" "$@"
fi

# ------------------------------------------------------------------------------
# 🎨 PALETA DE CORES ANSI DO TERMINAL (HERDA DO TERMINAL / CAELESTIA)
# ------------------------------------------------------------------------------
C_RESET="\033[0m"
C_BOLD="\033[1m"
C_DIM="\033[2m"
C_ITALIC="\033[3m"
C_UNDERLINE="\033[4m"

# Cores ANSI padrão (16 cores que respeitam o tema do Kitty/Caelestia)
C_BLACK="\033[30m"
C_RED="\033[31m"
C_GREEN="\033[32m"
C_YELLOW="\033[33m"
C_BLUE="\033[34m"
C_MAGENTA="\033[35m"
C_CYAN="\033[36m"
C_WHITE="\033[37m"

# Variações brilhantes e tons neutros
C_MUTED="\033[90m"
C_BORDER="\033[90m"
C_BRIGHT_RED="\033[91m"
C_BRIGHT_GREEN="\033[92m"
C_BRIGHT_YELLOW="\033[93m"
C_BRIGHT_BLUE="\033[94m"
C_BRIGHT_CYAN="\033[96m"
C_BRIGHT_WHITE="\033[97m"

# ------------------------------------------------------------------------------
# 🖥️ MODO GUI (WillOS Center)
# ------------------------------------------------------------------------------
# Com --gui a saída vira texto puro linha a linha, com marcadores de fase
# "::willos-phase::<id> <título>" que o willosctl converte em eventos JSON.
# O sudo passa a usar o askpass gráfico (SUDO_ASKPASS) em vez do terminal.
WILLOS_GUI=false
for willos_arg in "$@"; do
    [ "$willos_arg" = "--gui" ] && WILLOS_GUI=true
done
unset willos_arg
if [ "$WILLOS_GUI" = true ]; then
    for willos_color in C_RESET C_BOLD C_DIM C_ITALIC C_UNDERLINE C_BLACK C_RED C_GREEN C_YELLOW \
        C_BLUE C_MAGENTA C_CYAN C_WHITE C_MUTED C_BORDER C_BRIGHT_RED C_BRIGHT_GREEN \
        C_BRIGHT_YELLOW C_BRIGHT_BLUE C_BRIGHT_CYAN C_BRIGHT_WHITE; do
        printf -v "$willos_color" '%s' ""
    done
    unset willos_color
    sudo() { command sudo -A "$@"; }
fi

gui_phase() {
    [ "$WILLOS_GUI" = true ] && echo "::willos-phase::$1 $2"
    return 0
}

if [ -z "$REPO_DIR" ]; then
    SCRIPT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)"
    if [ -n "${WILLOS_REPO:-}" ] && [ -f "$WILLOS_REPO/flake.nix" ]; then
        REPO_DIR="$WILLOS_REPO"
    elif [ -f "$SCRIPT_ROOT/flake.nix" ]; then
        REPO_DIR="$SCRIPT_ROOT"
    elif [ -d "$HOME/willos" ] && [ -f "$HOME/willos/flake.nix" ]; then
        REPO_DIR="$HOME/willos"
    elif [ -d "$HOME/WillOS" ] && [ -f "$HOME/WillOS/flake.nix" ]; then
        REPO_DIR="$HOME/WillOS"
    elif [ -f "$PWD/flake.nix" ]; then
        REPO_DIR="$PWD"
    else
        echo "✗ repositório WillOS não encontrado." >&2
        exit 1
    fi
fi
SUDO_PID=""
EMERGENCY_SWAP_FILE=""

# ------------------------------------------------------------------------------
# 🛡️ LIMPEZA E TRAPS (Ctrl+C / EXIT / ERR)
# ------------------------------------------------------------------------------
error_handler() {
    local exit_code=$?
    local line_no=$1
    local cmd="$2"
    if [ "$exit_code" -ne 0 ]; then
        echo -e "\n${C_RED}✗ erro inesperado em ${BASH_SOURCE[1]:-$0}:${line_no}${C_RESET}"
        echo -e "  ${C_MUTED}comando:${C_RESET} ${cmd}  ${C_MUTED}código:${C_RESET} ${exit_code}\n"
    fi
}
trap 'error_handler $LINENO "$BASH_COMMAND"' ERR

cleanup() {
    tput cnorm 2>/dev/null || printf "\033[?25h" 2>/dev/null || true
    if [ -n "$SUDO_PID" ]; then
        kill "$SUDO_PID" 2>/dev/null || true
    fi
    if [ -n "$EMERGENCY_SWAP_FILE" ] && [ -f "$EMERGENCY_SWAP_FILE" ]; then
        sudo swapoff "$EMERGENCY_SWAP_FILE" 2>/dev/null || true
        sudo rm -f "$EMERGENCY_SWAP_FILE" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# ------------------------------------------------------------------------------
# 🔊 SONS E NOTIFICAÇÕES
# ------------------------------------------------------------------------------
play_sound() {
    local sound_type="$1"
    local sound_file=""
    if [ "$sound_type" = "success" ]; then
        sound_file="/run/current-system/sw/share/sounds/freedesktop/stereo/complete.oga"
    elif [ "$sound_type" = "error" ]; then
        sound_file="/run/current-system/sw/share/sounds/freedesktop/stereo/dialog-error.oga"
    fi

    if [ -n "$sound_file" ] && [ -f "$sound_file" ] && command -v pw-play >/dev/null 2>&1; then
        pw-play "$sound_file" >/dev/null 2>&1 &
    fi
}

send_notify() {
    local urgency="$1"
    local title="$2"
    local body="$3"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u "$urgency" -a "rebuild" -i "system-software-update" "$title" "$body" 2>/dev/null || true
    fi
}

# ------------------------------------------------------------------------------
# INTERFACE
# ------------------------------------------------------------------------------
UI_TITLE_WIDTH=34

current_generation() {
    readlink /nix/var/nix/profiles/system 2>/dev/null | grep -o 'system-[0-9]\+-link' | grep -o '[0-9]\+' || echo "1"
}

# Formata segundos como "7s" ou "1m12s".
fmt_duration() {
    local s="$1"
    if [ "$s" -ge 60 ]; then
        printf "%dm%02ds" $((s / 60)) $((s % 60))
    else
        printf "%ds" "$s"
    fi
}

# Linha de tarefa: "  ✓ título            tempo"
ui_row() {
    local mark="$1" title="$2" right="${3:-}"
    # Padding por caracteres visíveis (ignora cores e conta acentos/→ como 1).
    local plain
    plain=$(printf '%b' "$right" | sed 's/\x1b\[[0-9;]*m//g')
    local tpad=$((UI_TITLE_WIDTH - ${#title}))
    [ "$tpad" -lt 1 ] && tpad=1
    local rpad=$((7 - ${#plain}))
    [ "$rpad" -lt 0 ] && rpad=0
    printf "  %b %s%*s %*s${C_MUTED}%b${C_RESET}\n" "$mark" "$title" "$tpad" "" "$rpad" "" "$right"
}
ui_ok()   { ui_row "${C_GREEN}✓${C_RESET}" "$1" "${2:-}"; }
ui_fail() { ui_row "${C_RED}✗${C_RESET}" "$1" "${2:-}"; }
ui_skip() { ui_row "${C_MUTED}-${C_RESET}" "$1" "${2:-}"; }

# Detalhe recuado abaixo de uma tarefa.
ui_detail() { echo -e "    $1${C_RESET}"; }
ui_warn()   { echo -e "    ${C_YELLOW}! $1${C_RESET}"; }

print_header() {
    local host_name branch
    host_name=$(hostname 2>/dev/null || echo "nixos")
    branch=$(git -C "$REPO_DIR" branch --show-current 2>/dev/null || echo "main")
    echo -e "${C_BOLD}rebuild${C_RESET} ${C_MUTED}· ${host_name} · ${branch:-main} · gen $(current_generation)${C_RESET}\n"
}

# As etapas não imprimem cabeçalho no terminal; só sinalizam a fase para o WillOS Center.
print_step_header() {
    gui_phase "step$1" "$4"
}
print_step_done() { :; }
print_step_fail() { :; }

# Compatibilidade: ícone ignorado, mensagem recuada.
print_substep() { ui_detail "$2"; }

# ------------------------------------------------------------------------------
# EXECUÇÃO COM SPINNER
# ------------------------------------------------------------------------------
run_with_dynamic_hud() {
    local title="$1"
    shift 2
    local cmd=("$@")

    if [ "$WILLOS_GUI" = true ]; then
        run_streaming_for_gui "$title" "${cmd[@]}"
        return $?
    fi

    local frames=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
    local logfile
    logfile=$(mktemp /tmp/rebuild_task.XXXXXX)

    "${cmd[@]}" > "$logfile" 2>&1 &
    local pid=$!

    local is_interactive=false
    [ -t 1 ] && is_interactive=true

    local start_t
    start_t=$(date +%s)
    local i=0

    if [ "$is_interactive" = true ]; then
        tput civis 2>/dev/null || printf "\033[?25l" 2>/dev/null || true
        # Reserva 2 linhas: tarefa + status
        printf "\n\n\033[2A" 2>/dev/null || true
    fi

    while kill -0 "$pid" 2>/dev/null; do
        if [ "$is_interactive" = true ]; then
            local elapsed=$(( $(date +%s) - start_t ))
            local status_line=""
            if [ -s "$logfile" ]; then
                local raw_last
                raw_last=$(tail -n 5 "$logfile" 2>/dev/null | grep -v '^[[:space:]]*$' | tail -n 1 | tr -d '\r\n' || echo "")
                if [[ "$raw_last" =~ building.*\.drv ]]; then
                    status_line=$(echo "$raw_last" | sed "s/.*building '\/nix\/store\/[^-]*-//" | sed "s/\.drv'.*//")
                else
                    status_line="$raw_last"
                fi
            fi
            local cols
            cols=$(tput cols 2>/dev/null || echo 80)
            status_line="${status_line:0:$((cols - 6))}"
            printf "\r\033[K  ${C_CYAN}%s${C_RESET} %-${UI_TITLE_WIDTH}s ${C_MUTED}%7s${C_RESET}\n" \
                "${frames[$((i % ${#frames[@]}))]}" "$title" "$(fmt_duration "$elapsed")"
            printf "\r\033[K    ${C_MUTED}%s${C_RESET}\033[1A" "$status_line"
        fi
        ((i++)) || true
        sleep 0.08
    done

    local exit_code=0
    wait "$pid" 2>/dev/null || exit_code=$?

    local took
    took=$(fmt_duration $(( $(date +%s) - start_t )))

    if [ "$is_interactive" = true ]; then
        tput cnorm 2>/dev/null || printf "\033[?25h" 2>/dev/null || true
        # Limpa as 2 linhas do spinner
        printf "\r\033[K\n\r\033[K\033[1A" 2>/dev/null || true
    fi

    if [ "$exit_code" -eq 0 ]; then
        ui_ok "$title" "$took"
        rm -f "$logfile"
        return 0
    fi

    local persistent_log="/tmp/willos-rebuild.log"
    cp "$logfile" "$persistent_log" 2>/dev/null || true

    ui_fail "$title" "$took"
    if [ -s "$logfile" ]; then
        echo ""
        printf "%b" "$C_MUTED"
        tail -n 20 "$logfile" 2>/dev/null | sed "s/^/    /"
        printf "%b\n" "$C_RESET"
    else
        ui_detail "${C_MUTED}sem saída (código ${exit_code}): ${cmd[*]}"
    fi
    ui_detail "${C_MUTED}log: ${persistent_log}"

    rm -f "$logfile"
    return "$exit_code"
}

# Versão sem HUD para o WillOS Center: repassa cada linha em tempo real.
# O comando roda na shell atual (sem pipe) para reaproveitar o token do sudo.
run_streaming_for_gui() {
    local title="$1"
    shift
    local logfile
    logfile=$(mktemp /tmp/rebuild_task.XXXXXX)
    gui_phase "task" "$title"
    local exit_code=0
    "$@" > >(tee "$logfile") 2>&1 || exit_code=$?
    wait 2>/dev/null || true
    if [ "$exit_code" -eq 0 ]; then
        echo "✔ ${title}: concluído"
    else
        cp "$logfile" /tmp/willos-rebuild.log 2>/dev/null || true
        echo "✖ ${title}: falhou (código ${exit_code}). Log completo: /tmp/willos-rebuild.log"
    fi
    rm -f "$logfile"
    return "$exit_code"
}

# ------------------------------------------------------------------------------
# 🔍 DETECÇÃO E VALIDAÇÃO DO HARDWARE LOCAL
# ------------------------------------------------------------------------------

detect_ram_total_mb() {
    if [ -f /proc/meminfo ]; then
        local mem_kb
        mem_kb=$(awk '/MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null || echo "0")
        if [ "$mem_kb" -gt 0 ] 2>/dev/null; then
            echo $(( mem_kb / 1024 ))
            return 0
        fi
    fi
    echo "16384"
}

detect_swap_total_mb() {
    if [ -f /proc/meminfo ]; then
        local swap_kb
        swap_kb=$(awk '/SwapTotal:/ {print $2}' /proc/meminfo 2>/dev/null || echo "0")
        if [ "$swap_kb" -ge 0 ] 2>/dev/null; then
            echo $(( swap_kb / 1024 ))
            return 0
        fi
    fi
    echo "0"
}

ensure_sufficient_memory_and_swap() {
    local ram_mb
    ram_mb=$(detect_ram_total_mb)
    local swap_mb
    swap_mb=$(detect_swap_total_mb)
    local total_mem_mb=$((ram_mb + swap_mb))

    local ram_gb=$(( (ram_mb + 512) / 1024 ))
    local swap_gb=$(( (swap_mb + 512) / 1024 ))

    # Se a máquina tiver pouca RAM (< 8GB) e Swap insuficiente (< 2GB), aloca swap de emergência
    if [ "$ram_mb" -lt 8192 ] && [ "$swap_mb" -lt 2048 ]; then
        if command -v df >/dev/null 2>&1; then
            local avail_kb
            avail_kb=$(df -k "/" 2>/dev/null | awk 'NR==2 {print $4}' || echo "0")
            local free_disk_gb=$(( avail_kb / 1048576 ))
            if [ "$free_disk_gb" -ge 8 ]; then

                local swap_path="/tmp/willos_emergency.swap"
                if [ ! -f "$swap_path" ]; then
                    if sudo fallocate -l 4G "$swap_path" 2>/dev/null || sudo dd if=/dev/zero of="$swap_path" bs=1M count=4096 status=none 2>/dev/null; then
                        sudo chmod 600 "$swap_path" 2>/dev/null || true
                        sudo mkswap "$swap_path" >/dev/null 2>&1 || true
                        if sudo swapon "$swap_path" 2>/dev/null; then
                            EMERGENCY_SWAP_FILE="$swap_path"
                            ui_warn "pouca RAM (${ram_gb}GB, swap ${swap_gb}GB): swap temporário de 4GB ativado"
                        fi
                    fi
                elif ! swapon --show=NAME -no 2>/dev/null | grep -q "$swap_path"; then
                    if sudo swapon "$swap_path" 2>/dev/null; then
                        EMERGENCY_SWAP_FILE="$swap_path"
                        ui_warn "pouca RAM (${ram_gb}GB, swap ${swap_gb}GB): swap temporário reativado"
                    fi
                fi
            fi
        fi
    fi
}

ensure_boot_partition_mounted() {
    local hw_file="$1"

    if findmnt /boot >/dev/null 2>&1 || mountpoint -q /boot 2>/dev/null; then
        return 0
    fi

    # Tenta montar via /etc/fstab primeiro
    if sudo mount /boot 2>/dev/null; then
        return 0
    fi

    # Procura dispositivo do /boot em hardware-configuration.nix
    local boot_dev=""
    if [ -f "$hw_file" ]; then
        boot_dev=$(awk '/fileSystems\."\/boot"/ {in_boot=1} in_boot && /device[ \t]*=[ \t]*"([^"]+)"/ {match($0, /device[ \t]*=[ \t]*"([^"]+)"/, m); print m[1]; in_boot=0}' "$hw_file" 2>/dev/null || echo "")
    fi

    if [ -n "$boot_dev" ] && [ -e "$boot_dev" ]; then
        sudo mkdir -p /boot 2>/dev/null || true
        if sudo mount "$boot_dev" /boot 2>/dev/null; then
            return 0
        fi
    fi

    # Procura partições do tipo vfat/EFI no sistema
    local efi_dev
    efi_dev=$(lsblk -rnpo NAME,FSTYPE,MOUNTPOINT 2>/dev/null | awk '$2=="vfat" && $3=="" {print $1; exit}' || echo "")
    if [ -n "$efi_dev" ] && [ -e "$efi_dev" ]; then
        sudo mkdir -p /boot 2>/dev/null || true
        sudo mount "$efi_dev" /boot 2>/dev/null || true
    fi
}

# Assegura que o hardware local está pronto e configurado
ensure_local_hardware_ready() {
    local hw_target="$REPO_DIR/hardware-configuration.nix"

    if [ ! -f "$hw_target" ] && [ -f "/etc/nixos/hardware-configuration.nix" ]; then
        cp "/etc/nixos/hardware-configuration.nix" "$hw_target" 2>/dev/null || sudo cp "/etc/nixos/hardware-configuration.nix" "$hw_target" 2>/dev/null || true
        sudo chown "$USER:$(id -gn 2>/dev/null || echo "$USER")" "$hw_target" 2>/dev/null || true
    elif [ ! -f "$hw_target" ]; then
        if command -v nixos-generate-config >/dev/null 2>&1; then
            nixos-generate-config --show-hardware-config > "$hw_target" 2>/dev/null || sudo nixos-generate-config --show-hardware-config > "$hw_target" 2>/dev/null || true
            sudo chown "$USER:$(id -gn 2>/dev/null || echo "$USER")" "$hw_target" 2>/dev/null || true
        fi
    fi

    ensure_boot_partition_mounted "$hw_target"

    if [ ! -f "$REPO_DIR/local-config.nix" ]; then
        local detected_hn
        detected_hn=$(hostname 2>/dev/null || echo "")
        if [ -z "$detected_hn" ] || [ "$detected_hn" = "nixos" ]; then
            detected_hn="willos"
        fi

        local detected_gpu="none"
        if lspci 2>/dev/null | grep -iq "nvidia"; then
            detected_gpu="nvidia"
        elif lspci 2>/dev/null | grep -iE "vga|3d" | grep -iq "intel"; then
            detected_gpu="intel"
        elif lspci 2>/dev/null | grep -iE "vga|3d" | grep -iq "amd\|radeon"; then
            detected_gpu="amd"
        fi

        local local_username="${SUDO_USER:-${USER:-user}}"
        [[ "$local_username" =~ ^[a-z_][a-z0-9_-]*$ ]] || local_username="user"
        local local_home
        local_home=$(getent passwd "$local_username" 2>/dev/null | cut -d: -f6)
        [[ "$local_home" =~ ^/[A-Za-z0-9_./-]+$ ]] || local_home="/home/$local_username"
        local local_timezone
        local_timezone=$(timedatectl show -p Timezone --value 2>/dev/null || echo "UTC")
        [[ "$local_timezone" =~ ^[A-Za-z0-9_+./-]+$ ]] || local_timezone="UTC"
        local local_locale="${LANG:-en_US.UTF-8}"
        [[ "$local_locale" =~ ^[A-Za-z0-9_.@-]+$ ]] || local_locale="en_US.UTF-8"
        local local_xkb
        local_xkb=$(localectl status 2>/dev/null | sed -n 's/^[[:space:]]*X11 Layout:[[:space:]]*//p' | head -n1)
        [[ "$local_xkb" =~ ^[A-Za-z0-9_,+-]+$ ]] || local_xkb="us"
        local local_keymap
        local_keymap=$(localectl status 2>/dev/null | sed -n 's/^[[:space:]]*VC Keymap:[[:space:]]*//p' | head -n1)
        [[ "$local_keymap" =~ ^[A-Za-z0-9_+-]+$ ]] || local_keymap="us"

        cat <<EOF > "$REPO_DIR/local-config.nix"
# ==============================================================================
# 🛠️ WillOS - Configuração Local da Máquina
# Gerado automaticamente pelo rebuild.sh
# ==============================================================================
{ lib, ... }:

{
  networking.hostName = "${detected_hn}";
  myHardware.gpu.type = "${detected_gpu}";

  willos.local = {
    configured = true;
    username = "${local_username}";
    fullName = "${local_username}";
    homeDirectory = "${local_home}";
    repositoryDirectory = "${REPO_DIR}";
    gitName = "";
    gitEmail = "";
    timeZone = "${local_timezone}";
    locale = "${local_locale}";
    xkbLayout = "${local_xkb}";
    consoleKeyMap = "${local_keymap}";
    hyprlandMonitors = ''
      monitor = ,preferred,auto,1
    '';
  };
}
EOF
    fi

    # Garante que os arquivos locais permaneçam fora do índice Git
    git -C "$REPO_DIR" reset HEAD hardware-configuration.nix local-config.nix willos-center.json >/dev/null 2>&1 || true
}

# Interrompe o rebuild se a fronteira entre base pública e dados locais tiver
# sido removida. Arquivo ignorado não basta se ele já estiver rastreado.
assert_local_files_are_private() {
    local local_path
    for local_path in hardware-configuration.nix local-config.nix willos-center.json; do
        if ! git -C "$REPO_DIR" check-ignore -q -- "$local_path"; then
            echo -e "${C_RED}✖ Proteção Git ausente para ${local_path}.${C_RESET}" >&2
            echo -e "${C_YELLOW}O rebuild foi interrompido para não sincronizar dados desta máquina.${C_RESET}" >&2
            exit 1
        fi
        if git -C "$REPO_DIR" ls-files --error-unmatch -- "$local_path" >/dev/null 2>&1; then
            echo -e "${C_RED}✖ ${local_path} está rastreado pelo Git.${C_RESET}" >&2
            echo -e "${C_YELLOW}Remova-o do índice antes do rebuild: git rm --cached -- ${local_path}${C_RESET}" >&2
            exit 1
        fi
    done
}

# Impede vazamento de configurações específicas de hardware na base pública
assert_no_local_hardware_leak() {
    local leaks
    leaks=$(grep -rnE "^[[:space:]]*(env[[:space:]]*=[[:space:]]*AQ_DRM_DEVICES|export[[:space:]]+AQ_DRM_DEVICES)" \
        "$REPO_DIR/dotfiles" "$REPO_DIR/home.nix" "$REPO_DIR/configuration.nix" 2>/dev/null || true)
    if [ -n "$leaks" ]; then
        echo -e "${C_RED}✖ Erro de Isolamento: Configuração estática de GPU detectada na base pública!${C_RESET}" >&2
        echo -e "${C_YELLOW}$leaks${C_RESET}" >&2
        echo -e "${C_MUTED}A base pública é universal e compartilhada entre máquinas Intel, AMD e Nvidia.${C_RESET}" >&2
        echo -e "${C_MUTED}Use 'myHardware.gpu.type' no 'local-config.nix' e gerencie pelo 'modules/gpu.nix'.${C_RESET}" >&2
        exit 1
    fi
}

# Extrai a lista de partições e sistemas de arquivos do hardware-configuration.nix local
parse_host_disks() {
    local hw_file="$REPO_DIR/hardware-configuration.nix"
    if [ ! -f "$hw_file" ] && [ -f "/etc/nixos/hardware-configuration.nix" ]; then
        hw_file="/etc/nixos/hardware-configuration.nix"
    fi
    [ ! -f "$hw_file" ] && return 0

    awk '
    /fileSystems\./ {
        in_fs = 1;
        mount = "";
        if (match($0, /fileSystems\."([^"]+)"/, m)) mount = m[1];
        dev = "";
        fstype = "";
    }
    in_fs {
        if (match($0, /device[ \t]*=[ \t]*"([^"]+)"/, d)) dev = d[1];
        if (match($0, /fsType[ \t]*=[ \t]*"([^"]+)"/, t)) fstype = t[1];
        if ($0 ~ /};/) {
            if (mount != "") print "FS|" mount "|" (dev ? dev : "desconhecido") "|" (fstype ? fstype : "auto");
            in_fs = 0;
        }
    }
    /boot\.initrd\.luks\.devices\./ {
        if (match($0, /boot\.initrd\.luks\.devices\."([^"]+)"\.device[ \t]*=[ \t]*"([^"]+)"/, l)) {
            print "LUKS|" l[1] "|" l[2] "|crypto_LUKS";
        }
    }
    /swapDevices/ {
        in_swap = 1;
        swap_dev = "";
    }
    in_swap {
        if (match($0, /device[ \t]*=[ \t]*"([^"]+)"/, s)) swap_dev = s[1];
        if ($0 ~ /\];/) {
            if (swap_dev != "") print "SWAP|swap|" swap_dev "|swap";
            in_swap = 0;
        }
    }
    ' "$hw_file"
}

# Valida se um disco / UUID configurado existe ou está ativo no hardware atual
check_single_disk_status() {
    local kind="$1"
    local mount="$2"
    local dev="$3"
    local fstype="$4"

    if [ "$kind" = "FS" ]; then
        if [[ "$dev" == *"/by-uuid/"* ]]; then
            local uuid="${dev##*/}"
            if [ -e "/dev/disk/by-uuid/$uuid" ] || lsblk -no UUID 2>/dev/null | grep -wq "$uuid"; then
                local mnt_uuid
                mnt_uuid=$(findmnt -no UUID "$mount" 2>/dev/null || echo "")
                local mnt_src
                mnt_src=$(findmnt -no SOURCE "$mount" 2>/dev/null || echo "")
                if [ "$mnt_uuid" = "$uuid" ] || [ "$mnt_src" = "/dev/disk/by-uuid/$uuid" ]; then
                    echo "MOUNTED"
                else
                    echo "PRESENT"
                fi
                return 0
            else
                echo "MISSING"
                return 0
            fi
        elif [[ "$dev" =~ /dev/mapper/luks-(.+) ]]; then
            local luks_uuid="${BASH_REMATCH[1]}"
            if [ -e "$dev" ]; then
                local mnt_src
                mnt_src=$(findmnt -no SOURCE "$mount" 2>/dev/null || echo "")
                if [ "$mnt_src" = "$dev" ] || [[ "$mnt_src" == *"$dev"* ]]; then
                    echo "MOUNTED"
                else
                    echo "PRESENT"
                fi
                return 0
            elif [ -e "/dev/disk/by-uuid/$luks_uuid" ] || lsblk -no UUID 2>/dev/null | grep -wq "$luks_uuid"; then
                echo "PRESENT"
                return 0
            else
                echo "MISSING"
                return 0
            fi
        else
            if [ -e "$dev" ]; then
                if findmnt -M "$mount" -S "$dev" >/dev/null 2>&1; then
                    echo "MOUNTED"
                else
                    echo "PRESENT"
                fi
                return 0
            else
                echo "MISSING"
                return 0
            fi
        fi
    elif [ "$kind" = "SWAP" ]; then
        if [[ "$dev" == *"/by-uuid/"* ]]; then
            local uuid="${dev##*/}"
            if swapon --show=NAME -no 2>/dev/null | grep -wq "$uuid"; then
                echo "MOUNTED"
                return 0
            elif [ -e "/dev/disk/by-uuid/$uuid" ] || lsblk -no UUID 2>/dev/null | grep -wq "$uuid"; then
                echo "PRESENT"
                return 0
            else
                echo "MISSING"
                return 0
            fi
        elif [[ "$dev" =~ /dev/mapper/luks-(.+) ]]; then
            local luks_uuid="${BASH_REMATCH[1]}"
            if swapon --show=NAME -no 2>/dev/null | grep -q "$dev"; then
                echo "MOUNTED"
                return 0
            elif [ -e "$dev" ] || [ -e "/dev/disk/by-uuid/$luks_uuid" ] || lsblk -no UUID 2>/dev/null | grep -wq "$luks_uuid"; then
                echo "PRESENT"
                return 0
            else
                echo "MISSING"
                return 0
            fi
        else
            if swapon --show=NAME -no 2>/dev/null | grep -wq "$dev"; then
                echo "MOUNTED"
                return 0
            elif [ -e "$dev" ]; then
                echo "PRESENT"
                return 0
            else
                echo "MISSING"
                return 0
            fi
        fi
    elif [ "$kind" = "LUKS" ]; then
        if [[ "$dev" == *"/by-uuid/"* ]]; then
            local uuid="${dev##*/}"
            if [ -e "/dev/mapper/$mount" ]; then
                echo "MOUNTED"
                return 0
            elif [ -e "/dev/disk/by-uuid/$uuid" ] || lsblk -no UUID 2>/dev/null | grep -wq "$uuid"; then
                echo "PRESENT"
                return 0
            else
                echo "MISSING"
                return 0
            fi
        fi
    fi
    echo "MISSING"
}

# ------------------------------------------------------------------------------
# 📊 PAINEL DE AUDITORIA & CONFIRMAÇÃO PRÉ-REBUILD
# ------------------------------------------------------------------------------
show_preflight_audit() {
    local action="$1"
    local do_flake_update="$2"
    local skip_pull="$3"
    local skip_push="$4"

    local current_hn
    current_hn=$(hostname 2>/dev/null || echo "nixos")
    local current_gen
    current_gen=$(readlink /nix/var/nix/profiles/system 2>/dev/null | grep -o 'system-[0-9]\+-link' | grep -o '[0-9]\+' || echo "1")
    local branch
    branch=$(git -C "$REPO_DIR" branch --show-current 2>/dev/null || echo "main")

    local hw_file="$REPO_DIR/hardware-configuration.nix"
    local local_file="$REPO_DIR/local-config.nix"

    local host_gpu=""
    if [ -f "$local_file" ]; then
        host_gpu=$(grep -E "myHardware\.gpu\.type" "$local_file" 2>/dev/null | sed -E "s/.*\"([^\"]+)\".*/\1/" | head -n1 || echo "")
    fi
    if [ -z "$host_gpu" ] || [ "$host_gpu" = "auto" ]; then
        if lspci 2>/dev/null | grep -iq "nvidia"; then
            host_gpu="nvidia (detectado)"
        elif lspci 2>/dev/null | grep -iE "vga|3d" | grep -iq "intel"; then
            host_gpu="intel (detectado)"
        elif lspci 2>/dev/null | grep -iE "vga|3d" | grep -iq "amd\|radeon"; then
            host_gpu="amd (detectado)"
        else
            host_gpu="none"
        fi
    fi

    local host_cpu="Genérico"
    if grep -Eq "hardware\.cpu\.intel|kvm-intel" "$hw_file" 2>/dev/null || grep -iq "intel" /proc/cpuinfo 2>/dev/null; then
        host_cpu="Intel (kvm-intel)"
    elif grep -Eq "hardware\.cpu\.amd|kvm-amd" "$hw_file" 2>/dev/null || grep -iq "amd" /proc/cpuinfo 2>/dev/null; then
        host_cpu="AMD (kvm-amd)"
    fi

    local target_hn="$current_hn"
    if [ -f "$local_file" ]; then
        local found_hn
        found_hn=$(grep -E "networking\.hostName" "$local_file" 2>/dev/null | sed -E "s/.*\"([^\"]+)\".*/\1/" | head -n1 || echo "")
        [ -n "$found_hn" ] && target_hn="$found_hn"
    fi

    # Coleta lista de discos configurados
    local disks_raw
    disks_raw=$(parse_host_disks)

    local total_disks=0
    local matched_disks=0
    local missing_disks=0

    # printf conta bytes; o padding é feito por caracteres para não quebrar com acentos.
    kv_line() {
        local pad=$((9 - ${#1}))
        [ "$pad" -lt 1 ] && pad=1
        printf "  ${C_MUTED}%s%*s${C_RESET}%b\n" "$1" "$pad" "" "$2"
    }

    if [ "$target_hn" = "$current_hn" ]; then
        kv_line "host" "$current_hn"
    else
        kv_line "host" "$current_hn ${C_MUTED}→${C_RESET} ${C_CYAN}$target_hn${C_RESET}"
    fi
    kv_line "cpu" "$host_cpu"
    kv_line "gpu" "$host_gpu"

    local op_action="switch"
    [ "$action" = "boot" ] && op_action="boot ${C_MUTED}(só no bootloader)${C_RESET}"
    [ "$action" = "test" ] && op_action="test ${C_MUTED}(temporário)${C_RESET}"
    kv_line "modo" "$op_action"

    if [ "$do_flake_update" = true ]; then
        kv_line "flake" "${C_YELLOW}upgrade de todos os inputs${C_RESET}"
    elif [ "$skip_pull" = true ]; then
        kv_line "flake" "sem upgrade"
    else
        kv_line "flake" "sem upgrade ${C_MUTED}(agent-proxy atualizado)${C_RESET}"
    fi

    local git_str="pull + push ${C_MUTED}origin/$branch${C_RESET}"
    if [ "$skip_pull" = true ] && [ "$skip_push" = true ]; then
        git_str="${C_YELLOW}offline${C_RESET} ${C_MUTED}(sem pull e sem push)${C_RESET}"
    elif [ "$skip_pull" = true ]; then
        git_str="push ${C_MUTED}(sem pull)${C_RESET}"
    elif [ "$skip_push" = true ]; then
        git_str="pull ${C_MUTED}(sem push)${C_RESET}"
    fi
    kv_line "git" "$git_str"

    local status_output
    status_output=$(git -C "$REPO_DIR" status --short 2>/dev/null || echo "")
    local changed_count=0
    if [ -n "$status_output" ]; then
        changed_count=$(echo "$status_output" | grep -c -v '^[[:space:]]*$' || echo "0")
    fi
    kv_line "mudanças" "${changed_count} arquivo(s)"

    local disk_line=""
    local missing_lines=()
    if [ -n "$disks_raw" ]; then
        while IFS='|' read -r kind mount dev fstype; do
            [ -z "$kind" ] && continue
            ((total_disks++)) || true
            local status
            status=$(check_single_disk_status "$kind" "$mount" "$dev" "$fstype")

            local label="$mount"
            if [ "$kind" = "LUKS" ]; then
                label="luks"
                [[ "$mount" == luks-* ]] && label="luks ${mount:5:8}"
            fi

            [ -n "$disk_line" ] && disk_line+=" ${C_MUTED}·${C_RESET} "
            if [ "$status" = "MISSING" ]; then
                ((missing_disks++)) || true
                disk_line+="${label} ${C_RED}faltando${C_RESET}"
                missing_lines+=("$kind $label $dev")
            else
                ((matched_disks++)) || true
                disk_line+="${label} ${C_GREEN}ok${C_RESET}"
            fi
        done <<< "$disks_raw"
    else
        disk_line="${C_MUTED}nenhum declarado em hardware-configuration.nix${C_RESET}"
    fi
    kv_line "discos" "$disk_line"

    kv_line "geração" "$current_gen ${C_MUTED}→${C_RESET} $((current_gen + 1))"
    echo ""

    if [ "$missing_disks" -gt 0 ]; then
        local m
        for m in "${missing_lines[@]}"; do
            echo -e "  ${C_RED}✗ ${m}${C_RESET}"
        done
        echo -e "  ${C_YELLOW}! ${missing_disks} disco(s) não encontrado(s): confira o hardware-configuration.nix${C_RESET}\n"
    fi
}

# Diálogo interativo de confirmação pré-rebuild
interactive_preflight_confirm() {
    show_preflight_audit "$action" "$do_flake_update" "$skip_pull" "$skip_push"
    while true; do
        echo -ne "${C_BOLD}Continuar?${C_RESET} [S/n] "
        local user_input=""
        read -r user_input || true
        user_input=$(echo "$user_input" | tr '[:upper:]' '[:lower:]' | xargs)

        if [ -z "$user_input" ] || [ "$user_input" = "s" ] || [ "$user_input" = "sim" ] || [ "$user_input" = "y" ] || [ "$user_input" = "yes" ]; then
            echo ""
            return 0
        elif [ "$user_input" = "n" ] || [ "$user_input" = "nao" ] || [ "$user_input" = "não" ] || [ "$user_input" = "no" ] || [ "$user_input" = "cancel" ]; then
            echo -e "${C_MUTED}cancelado.${C_RESET}"
            exit 0
        else
            echo -e "${C_MUTED}responda s ou n.${C_RESET}"
        fi
    done
}

print_help() {
    cat <<EOF
uso: rebuild [opções] [mensagem de commit]

controle
  -y, --yes               pula a confirmação
  --dry-run, --info       só mostra o resumo (host, discos, git), sem aplicar
  --no-app-update-check   não consulta atualizações de apps
  --gui                   saída em texto puro para o WillOS Center

build
  -u, --upgrade           nix flake update antes do rebuild
  --boot                  adiciona ao bootloader sem ativar agora
  --test                  ativa temporariamente, sem virar padrão
  --show-trace            trace completo em erros do Nix
  --fast, --no-pull       pula o git pull
  --no-push               não envia o commit para o GitHub
  -h, --help              esta ajuda

exemplos
  rebuild
  rebuild --info
  rebuild "novos scripts e temas"
  rebuild --upgrade "atualização geral"
EOF
    exit 0
}

main() {
    local total_steps=5
    local skip_pull=false
    local skip_push=false
    local do_flake_update=false
    local action="switch"
    local auto_confirm=false
    local dry_run=false
    local check_app_updates=true
    local rebuild_args=()
    local commit_msg=""

    # Parsing de argumentos
    while [ $# -gt 0 ]; do
        case "$1" in
            -h|--help)
                print_help
                ;;
            --no-push)
                skip_push=true
                ;;
            --fast|--no-pull)
                skip_pull=true
                ;;
            -u|--upgrade)
                do_flake_update=true
                ;;
            --boot)
                action="boot"
                ;;
            --test)
                action="test"
                ;;
            -y|--yes|--no-confirm)
                auto_confirm=true
                ;;
            --dry-run|--info)
                dry_run=true
                ;;
            --no-app-update-check)
                check_app_updates=false
                ;;
            --gui)
                # Tratado no início do script (WILLOS_GUI); implica --yes.
                auto_confirm=true
                ;;
            -H|--host|--host=*|--profile|--profile=*)
                echo -e "${C_RED}✖ WillOS não usa perfis por máquina.${C_RESET}" >&2
                echo -e "${C_YELLOW}Defina hostname, GPU e demais particularidades em local-config.nix.${C_RESET}" >&2
                exit 2
                ;;
            --show-trace|-v|--verbose|-L|--print-build-logs|--quiet|-k|--keep-going|-K|--keep-failed|--fallback|--repair|--refresh|--offline|--accept-flake-config)
                rebuild_args+=("$1")
                ;;
            -j|--max-jobs|--cores)
                rebuild_args+=("$1" "$2")
                shift
                ;;
            --option)
                rebuild_args+=("$1" "$2" "$3")
                shift 2
                ;;
            -j*|--max-jobs*|--cores*|--option*)
                rebuild_args+=("$1")
                ;;
            -*)
                # Ignora flags não reconhecidas pelo nixos-rebuild sem interromper o rebuild
                ;;
            *)
                if [ -z "$commit_msg" ]; then
                    commit_msg="$1"
                else
                    commit_msg="$commit_msg $1"
                fi
                ;;
        esac
        shift
    done

    # Exibe o cabeçalho dinâmico
    print_header

    # Garante que os arquivos locais de hardware estão prontos
    ensure_local_hardware_ready
    assert_local_files_are_private
    assert_no_local_hardware_leak

    # Se modo dry-run / info solicitado, apenas exibe a auditoria e encerra
    if [ "$dry_run" = true ]; then
        show_preflight_audit "$action" "$do_flake_update" "$skip_pull" "$skip_push"
        if [ "$check_app_updates" = true ] && [ -x "$REPO_DIR/scripts/check-app-updates.sh" ]; then
            bash "$REPO_DIR/scripts/check-app-updates.sh" --report-only || true
        fi
        exit 0
    fi

    # Confirmação interativa de segurança se não foi passado --yes
    if [ "$auto_confirm" = false ]; then
        if [ -t 0 ] || [ -r /dev/tty ]; then
            interactive_preflight_confirm
        else
            show_preflight_audit "$action" "$do_flake_update" "$skip_pull" "$skip_push"
        fi
    else
        show_preflight_audit "$action" "$do_flake_update" "$skip_pull" "$skip_push"
    fi

    local global_start_time
    global_start_time=$(date +%s)

    local branch
    branch=$(git -C "$REPO_DIR" branch --show-current 2>/dev/null || echo "main")
    if [ -z "$branch" ]; then
        branch="main"
    fi

    # O WillOS só tem a branch main (regra no AGENTS.md)
    git -C "$REPO_DIR" config core.hooksPath .githooks 2>/dev/null || true
    if [ "$branch" != "main" ]; then
        echo "✖ O WillOS só usa a branch main, e o repositório está em '$branch'." >&2
        echo "  Leve as mudanças para a main (git switch main) e rode de novo." >&2
        exit 1
    fi

    # Captura a geração atual antes do rebuild
    local old_profile_link
    old_profile_link=$(readlink -f /nix/var/nix/profiles/system 2>/dev/null || echo "")
    local old_gen_num
    old_gen_num=$(readlink /nix/var/nix/profiles/system 2>/dev/null | grep -o 'system-[0-9]\+-link' | grep -o '[0-9]\+' || echo "1")

    # Validação antecipada do SUDO para que a senha não interrompa as animações
    if [ "$WILLOS_GUI" = true ] && ! sudo -n true 2>/dev/null; then
        if [ -z "${SUDO_ASKPASS:-}" ]; then
            echo "✖ Modo --gui sem SUDO_ASKPASS: não há como pedir a senha de administrador." >&2
            exit 1
        fi
        gui_phase "auth" "Autenticação de administrador"
        sudo -v || { echo "✖ Autenticação cancelada." >&2; exit 1; }
    elif ! sudo -n true 2>/dev/null; then
        sudo -v
    fi

    # Mantém o token sudo ativo em segundo plano durante a compilação
    while true; do sudo -n true 2>/dev/null; sleep 30; done &
    SUDO_PID=$!

    # ==========================================================================
    # FASE 1: SINCRONIZAÇÃO GIT & DETECÇÃO DE ALTERAÇÕES
    # ==========================================================================
    print_step_header "1" "$total_steps" "" "Sincronização do repositório"

    # Isola arquivos locais antes de sincronizar com a nuvem
    git -C "$REPO_DIR" reset HEAD hardware-configuration.nix local-config.nix willos-center.json >/dev/null 2>&1 || true

    if [ "$skip_pull" = true ]; then
        ui_skip "git pull" "pulado"
    else
        if ! run_with_dynamic_hud "git pull" "" env GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes}" git -C "$REPO_DIR" pull --rebase --autostash origin "$branch"; then
            ui_warn "sem conexão com origin, seguindo local"
        fi
    fi

    # Detecta arquivos modificados localmente
    local status_output
    status_output=$(git -C "$REPO_DIR" status --short 2>/dev/null || echo "")
    local changed_count=0
    if [ -n "$status_output" ]; then
        changed_count=$(echo "$status_output" | grep -c -v '^[[:space:]]*$' || echo "0")
    fi

    if [ "$changed_count" -gt 0 ]; then
        while IFS= read -r line; do
            [ -z "$line" ] && continue
            local mod_type="${line:0:2}"
            local file_path="${line:3}"
            if [[ "$mod_type" == *"M"* ]]; then
                ui_detail "${C_YELLOW}M${C_RESET} ${file_path}"
            elif [[ "$mod_type" == *"?"* ]] || [[ "$mod_type" == *"A"* ]]; then
                ui_detail "${C_GREEN}A${C_RESET} ${file_path}"
            elif [[ "$mod_type" == *"D"* ]]; then
                ui_detail "${C_RED}D${C_RESET} ${file_path}"
            else
                ui_detail "${C_MUTED}${mod_type// /}${C_RESET} ${file_path}"
            fi
        done <<< "$(echo "$status_output" | head -n 6)"

        if [ "$changed_count" -gt 6 ]; then
            local extra_files=$((changed_count - 6))
            ui_detail "${C_MUTED}… mais ${extra_files}"
        fi
    fi

    print_step_done "Auditoria de repositório concluída."

    # Atualização individual de apps após a confirmação do rebuild e sincronização Git.
    if [ "$check_app_updates" = true ] && [ -x "$REPO_DIR/scripts/check-app-updates.sh" ]; then
        if [ "$auto_confirm" = false ] && [ -t 0 ] && [ -t 1 ]; then
            WILLOS_APP_UPDATES_APPROVED=true bash "$REPO_DIR/scripts/check-app-updates.sh" --apply || true
        else
            bash "$REPO_DIR/scripts/check-app-updates.sh" --non-interactive || true
        fi
    fi

    # ==========================================================================
    # FASE 2: PREPARAÇÃO DO NIX FLAKE & INTEGRIDADE
    # ==========================================================================
    print_step_header "2" "$total_steps" "" "Preparação do flake"
    # Atualiza sempre o input do projeto agent-proxy para a versão mais recente upstream
    if [ "$skip_pull" = false ] && [ "$do_flake_update" = false ]; then
        if ! run_with_dynamic_hud "agent-proxy" "" nix flake update agent-proxy --flake "$REPO_DIR"; then
            ui_warn "agent-proxy não atualizado, usando versão em cache"
        fi
    fi

    # Se houver clone local do projeto em Documentos/projetos, sincroniza via Git
    if [ -d "$HOME/Documents/projetos/pessoal/agent-proxy/.git" ] && [ "$skip_pull" = false ]; then
        git -C "$HOME/Documents/projetos/pessoal/agent-proxy" pull --rebase >/dev/null 2>&1 || true
    fi

    if [ "$do_flake_update" = true ]; then
        run_with_dynamic_hud "flake update" "" nix flake update --flake "$REPO_DIR"
    fi

    # Indexa alterações do repositório (incluindo flake.lock atualizado) mantendo arquivos locais ignorados
    run_with_dynamic_hud "git add" "" git -C "$REPO_DIR" add -A
    git -C "$REPO_DIR" reset HEAD hardware-configuration.nix local-config.nix willos-center.json >/dev/null 2>&1 || true

    print_step_done "Flake indexado e pronto para compilação."

    # ==========================================================================
    # FASE 3: COMPILAÇÃO & ATIVAÇÃO DO SISTEMA
    # ==========================================================================
    print_step_header "3" "$total_steps" "" "Compilação e ativação ($action)"

    # Limpeza preventiva e resolução de conflitos de unidades transientes do systemd
    if sudo systemctl is-active --quiet nixos-rebuild-switch-to-configuration.service 2>/dev/null; then
        ui_detail "${C_MUTED}aguardando ativação anterior terminar…"
        local wait_count=0
        while sudo systemctl is-active --quiet nixos-rebuild-switch-to-configuration.service 2>/dev/null; do
            sleep 1
            ((wait_count++)) || true
            if [ "$wait_count" -ge 6 ]; then
                ui_warn "ativação anterior travada, parando a unidade"
                sudo systemctl stop nixos-rebuild-switch-to-configuration.service 2>/dev/null || true
                break
            fi
        done
    fi
    sudo systemctl reset-failed nixos-rebuild-switch-to-configuration.service 2>/dev/null || true

    # Validação e preparação de memória RAM e Swap para compilação segura
    ensure_sufficient_memory_and_swap

    # Calibração adaptativa de recursos para prevenir Out-Of-Memory (OOM)
    local has_custom_jobs=false
    for arg in "${rebuild_args[@]}"; do
        if [[ "$arg" =~ -j|--max-jobs|--cores ]]; then
            has_custom_jobs=true
            break
        fi
    done

    if [ "$has_custom_jobs" = false ]; then
        local ram_mb
        ram_mb=$(detect_ram_total_mb)
        if [ "$ram_mb" -le 4096 ]; then
            rebuild_args+=("--max-jobs" "1" "--cores" "2")
            ui_warn "RAM ≤ 4GB: usando --max-jobs 1"
        elif [ "$ram_mb" -le 8192 ]; then
            rebuild_args+=("--max-jobs" "2")
        fi
    fi

    local rebuild_success=false
    if run_with_dynamic_hud "nixos-rebuild $action" "" env FLAKE_DIR="$REPO_DIR" nixos-rebuild "$action" --sudo --impure --flake "$REPO_DIR#willos" "${rebuild_args[@]}"; then
        rebuild_success=true
    else
        local persistent_log="/tmp/willos-rebuild.log"
        # Auto-recuperação resiliente para discrepância de narHash em fontes Apple / devimages
        if [ -f "$persistent_log" ] && grep -qiE "narHash mismatch|hash mismatch.*(devimages|apple)|devimages-cdn\.apple\.com|apple-fonts" "$persistent_log" 2>/dev/null; then
            ui_warn "hash das fontes da Apple mudou, atualizando flake.lock e tentando de novo"
            # O hash quebrado fica nos inputs aninhados (apple-fonts/sf-pro etc.,
            # arquivos .dmg que a Apple troca sem mudar a URL); atualizar só o
            # apple-fonts reaproveita o lock antigo dele e não resolve.
            local apple_inputs=()
            local apple_input
            if command -v jq >/dev/null 2>&1; then
                while IFS= read -r apple_input; do
                    [ -n "$apple_input" ] && apple_inputs+=("apple-fonts/$apple_input")
                done < <(jq -r '.nodes as $n | $n["apple-fonts"].inputs // {} | to_entries[]
                    | select((.value | type) == "string" and $n[.value].locked.type == "file") | .key' \
                    "$REPO_DIR/flake.lock" 2>/dev/null)
            fi
            [ ${#apple_inputs[@]} -gt 0 ] || apple_inputs=("apple-fonts/sf-pro" "apple-fonts/sf-mono")
            if nix flake update "${apple_inputs[@]}" --flake "$REPO_DIR" >/dev/null 2>&1 || nix flake update apple-fonts --flake "$REPO_DIR" >/dev/null 2>&1; then
                run_git -C "$REPO_DIR" add flake.lock >/dev/null 2>&1 || true
                if run_with_dynamic_hud "nixos-rebuild $action (retry)" "" env FLAKE_DIR="$REPO_DIR" nixos-rebuild "$action" --sudo --impure --flake "$REPO_DIR#willos" "${rebuild_args[@]}"; then
                    rebuild_success=true
                fi
            fi
        fi
    fi

    if [ "$rebuild_success" = false ]; then
        print_step_fail "Falha durante a reconstrução do WillOS."
        play_sound "error"
        send_notify "critical" "Rebuild falhou" "Geração ${old_gen_num} continua ativa. Log: /tmp/willos-rebuild.log"

        local persistent_log="/tmp/willos-rebuild.log"
        local is_oom=false
        local is_boot_err=false
        local is_hash_err=false
        local is_nvidia_err=false
        if [ -f "$persistent_log" ]; then
            if grep -qiE "SIGKILL|died with <Signals\.SIGKILL|out of memory|oom-killer|Killed" "$persistent_log" 2>/dev/null; then
                is_oom=true
            fi
            if grep -qiE "efiSysMountPoint.*not a mounted partition|Failed to install bootloader|builder for .*check-mountpoints\.drv.*failed" "$persistent_log" 2>/dev/null; then
                is_boot_err=true
            fi
            if grep -qiE "narHash mismatch|hash mismatch.*(devimages|apple)|devimages-cdn\.apple\.com|apple-fonts" "$persistent_log" 2>/dev/null; then
                is_hash_err=true
            fi
            if grep -qiE "Driver/library version mismatch|nvidia-container-toolkit-cdi-generator\.service.*failed|Failed to start Container Device Interface \(CDI\) for Nvidia generator" "$persistent_log" 2>/dev/null; then
                is_nvidia_err=true
            fi
        fi

        echo -e "\n${C_RED}✗ rebuild falhou${C_RESET}${C_MUTED}; geração ${old_gen_num} continua ativa${C_RESET}"
        if [ "$is_boot_err" = true ]; then
            echo -e "  /boot não está montado. confira o hardware-configuration.nix e monte a partição EFI:"
            echo -e "  ${C_CYAN}sudo mount /boot${C_RESET}  ${C_MUTED}depois: rebuild${C_RESET}"
        elif [ "$is_hash_err" = true ]; then
            echo -e "  hash das fontes da Apple mudou no CDN. atualize o input e rode de novo:"
            echo -e "  ${C_CYAN}nix flake update apple-fonts${C_RESET}  ${C_MUTED}depois: rebuild${C_RESET}"
        elif [ "$is_oom" = true ]; then
            echo -e "  sem memória (OOM). ative swap ou limite os jobs:"
            echo -e "  ${C_CYAN}rebuild --max-jobs 1${C_RESET}"
        elif [ "$is_nvidia_err" = true ]; then
            echo -e "  driver NVIDIA atualizado; a nova geração já está no bootloader. reinicie:"
            echo -e "  ${C_CYAN}systemctl reboot${C_RESET}"
        else
            echo -e "  para o trace completo: ${C_CYAN}rebuild --show-trace${C_RESET}"
        fi
        echo -e "  ${C_MUTED}log: ${persistent_log}${C_RESET}\n"
        exit 1
    fi

    print_step_done "Compilação e ativação concluídas com sucesso!"

    # ==========================================================================
    # FASE 4: AUDITORIA DE PACOTES & NOVA GERAÇÃO
    # ==========================================================================
    print_step_header "4" "$total_steps" "" "Comparação de gerações"

    local new_profile_link
    new_profile_link=$(readlink -f /nix/var/nix/profiles/system 2>/dev/null || echo "")
    local new_gen_num
    new_gen_num=$(readlink /nix/var/nix/profiles/system 2>/dev/null | grep -o 'system-[0-9]\+-link' | grep -o '[0-9]\+' || echo "$old_gen_num")

    local count_added=0
    local count_updated=0
    local count_removed=0
    declare -a diff_highlights=()

    if [ -n "$old_profile_link" ] && [ -n "$new_profile_link" ] && [ "$old_profile_link" != "$new_profile_link" ]; then
        local diff_text
        diff_text=$(nix store diff-closures "$old_profile_link" "$new_profile_link" 2>/dev/null || echo "")

        while IFS= read -r line; do
            [ -z "$line" ] && continue
            if [[ "$line" == *"∅ →"* ]]; then
                ((count_added++)) || true
                local pkg_name
                pkg_name=$(echo "$line" | cut -d':' -f1 | xargs)
                local details
                details=$(echo "$line" | cut -d':' -f2- | sed 's/∅ →//' | xargs)
                if [ ${#diff_highlights[@]} -lt 6 ]; then
                    diff_highlights+=("${C_GREEN}+${C_RESET} ${pkg_name} ${C_MUTED}${details}${C_RESET}")
                fi
            elif [[ "$line" == *"→ ∅"* ]]; then
                ((count_removed++)) || true
                local pkg_name
                pkg_name=$(echo "$line" | cut -d':' -f1 | xargs)
                local details
                details=$(echo "$line" | cut -d':' -f2- | sed 's/→ ∅//' | xargs)
                if [ ${#diff_highlights[@]} -lt 6 ]; then
                    diff_highlights+=("${C_RED}-${C_RESET} ${pkg_name} ${C_MUTED}${details}${C_RESET}")
                fi
            elif [[ "$line" == *"→"* ]]; then
                ((count_updated++)) || true
                local pkg_name
                pkg_name=$(echo "$line" | cut -d':' -f1 | xargs)
                local details
                details=$(echo "$line" | cut -d':' -f2- | xargs)
                if [ ${#diff_highlights[@]} -lt 6 ]; then
                    diff_highlights+=("${C_YELLOW}~${C_RESET} ${pkg_name} ${C_MUTED}${details}${C_RESET}")
                fi
            fi
        done <<< "$diff_text"

        local gen_label="gen ${old_gen_num} → ${new_gen_num}"
        [ "$old_gen_num" = "$new_gen_num" ] && gen_label="gen ${new_gen_num}"
        ui_ok "$gen_label" "${C_GREEN}+${count_added}${C_RESET} ${C_YELLOW}~${count_updated}${C_RESET} ${C_RED}-${count_removed}${C_RESET}"

        for highlight in "${diff_highlights[@]}"; do
            ui_detail "$highlight"
        done

        local total_diff_count=$((count_added + count_updated + count_removed))
        if [ "$total_diff_count" -gt 6 ]; then
            ui_detail "${C_MUTED}… mais $((total_diff_count - 6))"
        fi
    else
        ui_ok "gen ${new_gen_num}" "sem mudanças"
    fi

    print_step_done "Auditoria de pacotes finalizada."

    # ==========================================================================
    # FASE 5: SNAPSHOT GIT & SINCRONIZAÇÃO EM NUVEM
    # ==========================================================================
    print_step_header "5" "$total_steps" "" "Commit e push"

    local commit_sha=""

    # Adiciona todas as modificações reais (rastreadas ou novos arquivos não ignorados)
    git -C "$REPO_DIR" add -A

    # Garante que arquivos locais e específicos da máquina nunca sejam incluídos no commit
    git -C "$REPO_DIR" reset HEAD hardware-configuration.nix local-config.nix willos-center.json >/dev/null 2>&1 || true

    # Se houver alterações staged reais para commit
    if ! git -C "$REPO_DIR" diff --staged --quiet; then
        if [ -z "$commit_msg" ]; then
            local ts
            ts=$(date "+%Y-%m-%d %H:%M:%S")
            commit_msg="rebuild(willos): Gen #${new_gen_num} • ${ts}"
        fi

        if git -C "$REPO_DIR" commit -m "$commit_msg" >/dev/null 2>&1; then
            commit_sha=$(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo "")
            ui_ok "commit ${commit_sha}"
            ui_detail "${C_MUTED}${commit_msg}"
        fi
    else
        ui_skip "commit" "nada"
        commit_sha=$(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo "")
    fi

    # Garante que os arquivos locais permaneçam fora do Git
    git -C "$REPO_DIR" reset HEAD hardware-configuration.nix local-config.nix willos-center.json >/dev/null 2>&1 || true

    if [ "$skip_push" = true ]; then
        ui_skip "push" "pulado"
    elif ! run_with_dynamic_hud "push origin/$branch" "" env GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes}" git -C "$REPO_DIR" push origin "$branch"; then
        ui_warn "push falhou; o rebuild local está aplicado"
    fi

    print_step_done "Sincronização remota finalizada."

    # Sincronização da paleta Caelestia/KDE
    if [ -f "$REPO_DIR/dotfiles/caelestia/sync-kde.sh" ]; then
        bash "$REPO_DIR/dotfiles/caelestia/sync-kde.sh" >/dev/null 2>&1 || true
    fi

    # Se o switch reiniciou o rtkit, o xdg-desktop-portal fica com os limites de realtime
    # antigos (RTTimeUSecMax=0). O PipeWire dos apps lê esse 0, aplica RLIMIT_RTTIME=0 e o
    # kernel mata com SIGKILL qualquer app que abra áudio (ex.: dashboard do Caelestia).
    local rtkit_ts portal_ts
    rtkit_ts=$(systemctl show rtkit-daemon -p ActiveEnterTimestampMonotonic --value 2>/dev/null || echo 0)
    portal_ts=$(systemctl --user show xdg-desktop-portal -p ActiveEnterTimestampMonotonic --value 2>/dev/null || echo 0)
    if [ "${rtkit_ts:-0}" -gt "${portal_ts:-0}" ] && [ "${portal_ts:-0}" -gt 0 ]; then
        systemctl --user try-restart xdg-desktop-portal.service >/dev/null 2>&1 || true
    fi

    # Reinicia o Caelestia Shell para carregar a nova versão/patches sem incompatibilidade de caminho.
    # Mata só a instância do Caelestia (não o WillOS Center, que também é quickshell) e
    # relança pelo Hyprland, num scope próprio: se fosse filho deste script, morreria
    # junto quando o terminal (ou o WillOS Center) fechasse.
    # O padrão casa com qualquer versão em execução: `caelestia shell stop` só enxerga a
    # instância do mesmo caminho no store, que muda a cada atualização.
    local shell_pattern='quickshell .*/share/caelestia-shell( |$)'
    if command -v caelestia >/dev/null 2>&1 && pgrep -u "$(id -u)" -f "$shell_pattern" >/dev/null 2>&1; then
        pkill -u "$(id -u)" -f "$shell_pattern" >/dev/null 2>&1 || true
        local _w=0
        while pgrep -u "$(id -u)" -f "$shell_pattern" >/dev/null 2>&1 && [ "$_w" -lt 30 ]; do
            sleep 0.1; _w=$((_w + 1))
        done
        hyprctl dispatch 'hl.dsp.exec_cmd("uwsm app -s b -- caelestia shell start -d")' >/dev/null 2>&1 \
            || systemd-run --user --scope --quiet caelestia shell start -d >/dev/null 2>&1 || true
    fi

    # Resumo final
    local time_formatted
    time_formatted=$(fmt_duration $(( $(date +%s) - global_start_time )))
    echo -e "\n${C_GREEN}${C_BOLD}Pronto${C_RESET} ${C_MUTED}em ${time_formatted}${C_RESET}\n"

    play_sound "success"
    send_notify "normal" "Rebuild concluído" "Geração ${new_gen_num} ativa em ${time_formatted}."
}

main "$@"
