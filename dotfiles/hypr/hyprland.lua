-- =============================================================================
-- WillOS - configuração do Hyprland (API Lua, Hyprland >= 0.57)
--
-- A partir do 0.57 o Hyprland só lê ~/.config/hypr/hyprland.lua; o formato
-- antigo (hyprland.conf / hyprlang) deixou de ser suportado.
--
-- Arquivos locais (fora do Git), carregados via require() e recarregados
-- automaticamente pelo Hyprland quando mudam:
--   ~/.config/hypr/monitors.lua        (gerado pelo nwg-displays)
--   ~/.config/hypr/scheme/current.lua  (cores geradas pelo Caelestia)
-- Se só existir a versão .conf antiga desses arquivos, ela é convertida aqui.
-- =============================================================================

local home = os.getenv("HOME") or ""
local hyprDir = home .. "/.config/hypr"

local function readLines(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local lines = {}
    for line in f:lines() do lines[#lines + 1] = line end
    f:close()
    return lines
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split(s, sep)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = trim(part) end
    return out
end

local function fileExists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

------------------
---- MONITORES ----
------------------

-- Converte uma linha "monitor = NOME,MODO,POS,ESCALA[,chave,valor...]" (formato antigo).
local function legacyMonitor(value)
    local p = split(value, ",")
    local spec = { output = p[1] or "" }
    if p[2] == "disable" or p[2] == "disabled" then
        spec.disabled = true
        hl.monitor(spec)
        return
    end
    spec.mode = p[2] ~= "" and p[2] or "preferred"
    spec.position = (p[3] and p[3] ~= "") and p[3] or "auto"
    spec.scale = (p[4] and p[4] ~= "") and (tonumber(p[4]) or p[4]) or "auto"
    local i = 5
    while p[i] do
        local key, val = p[i], p[i + 1]
        if key == "mirror" or key == "cm" or key == "sdr_eotf" then
            spec[key] = val
        elseif key ~= "" and val then
            spec[key] = tonumber(val) or val
        end
        i = i + 2
    end
    hl.monitor(spec)
end

-- Converte "workspace = ID, monitor:X, default:true, persistent:true" (formato antigo).
local function legacyWorkspace(value)
    local p = split(value, ",")
    local spec = { workspace = p[1] }
    for i = 2, #p do
        local k, v = p[i]:match("^([%w_]+):(.*)$")
        if k == "monitor" then spec.monitor = v
        elseif k == "default" or k == "persistent" then spec[k] = (v == "true" or v == "1")
        end
    end
    hl.workspace_rule(spec)
end

local function loadLegacyMonitors(path)
    local lines = readLines(path)
    if not lines then return false end
    for _, line in ipairs(lines) do
        local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if key == "monitor" then legacyMonitor(value)
        elseif key == "workspace" then legacyWorkspace(value)
        end
    end
    return true
end

-- Inicializado a partir de local-config.nix e editável pelo nwg-displays.
if fileExists(hyprDir .. "/monitors.lua") then
    local ok, err = pcall(require, "monitors")
    if not ok then
        hl.notification.create({ text = "WillOS: erro em monitors.lua: " .. tostring(err), timeout = 10000, color = "rgba(ff5555ff)" })
        loadLegacyMonitors(hyprDir .. "/monitors.conf")
    end
else
    loadLegacyMonitors(hyprDir .. "/monitors.conf")
end

-- Monitor virtual headless (Sunshine/Moonlight streaming)
hl.monitor({ output = "HEADLESS-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
-- Qualquer outro monitor
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-------------------------------
---- VARIÁVEIS DE AMBIENTE ----
-------------------------------

hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("WLR_NO_HARDWARE_CURSORS", "1")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("BROWSER", "firefox")
hl.env("GTK_USE_PORTAL", "1")
hl.env("NIXOS_OZONE_WL", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

---------------
---- CORES ----
---------------

-- Padrão / fallback caso o tema dinâmico ainda não tenha sido gerado.
local colors = { primary = "c2c1ff", outlineVariant = "47464f" }

-- Cores dinâmicas geradas pelo Caelestia (current.lua; current.conf no formato antigo).
local schemeLoaded = false
if fileExists(hyprDir .. "/scheme/current.lua") then
    local ok, scheme = pcall(require, "scheme.current")
    if ok and type(scheme) == "table" then
        for k, v in pairs(scheme) do colors[k] = v end
        schemeLoaded = true
    end
end
if not schemeLoaded then
    for _, line in ipairs(readLines(hyprDir .. "/scheme/current.conf") or {}) do
        local name, value = line:match("^%s*%$([%w_]+)%s*=%s*(%x+)%s*$")
        if name then colors[name] = value end
    end
end

--------------------
---- APARÊNCIA -----
--------------------

hl.config({
    input = {
        kb_layout = "@WILLOS_XKB_LAYOUT@",
        numlock_by_default = true,
        follow_mouse = 1,
        -- Perfil plano: sem aceleração do ponteiro.
        accel_profile = "flat",
        touchpad = {
            natural_scroll = true,
        },
        -- Monitor da tela sensível ao toque: definido em local-config.nix
        -- (willos.local.touchscreenOutput), nunca fixo aqui.
        touchdevice = {
            output = "@WILLOS_TOUCH_OUTPUT@",
        },
    },

    -- Desabilitar cursores de hardware resolve piscadas e desaparecimento na GPU Nvidia.
    cursor = {
        no_hardware_cursors = true,
        enable_hyprcursor = true,
        inactive_timeout = 0,
        -- Com mouse o cursor não some ao tocar na tela; o pointer-presence.py
        -- liga isto de volta quando não há nenhum mouse/touchpad conectado.
        hide_on_touch = false,
    },

    binds = {
        pass_mouse_when_bound = false,
        scroll_event_delay = 0,
    },

    general = {
        gaps_in = 6,
        gaps_out = 12,
        border_size = 2,
        col = {
            active_border = "rgba(" .. colors.primary .. "ee)",
            inactive_border = "rgba(" .. colors.outlineVariant .. "66)",
        },
        layout = "dwindle",
    },

    decoration = {
        rounding = 16,

        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            popups = true,
            new_optimizations = true,
            xray = false,
            noise = 0.01,
            contrast = 1.0,
            brightness = 1.0,
            vibrancy = 0.15,
            vibrancy_darkness = 0.05,
        },

        shadow = {
            enabled = true,
            range = 18,
            render_power = 2,
            color = "rgba(00000025)",
            color_inactive = "rgba(00000010)",
        },
    },

    animations = {
        enabled = true,
    },
})

---------------------------
---- INICIALIZAÇÃO -------
---------------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor Bibata-Modern-Ice 24")

    -- Importa variáveis de ambiente para systemd e D-Bus
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE SSH_AUTH_SOCK")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE SSH_AUTH_SOCK")

    -- GNOME Keyring (segredos e credenciais) e agente de autenticação Polkit
    hl.exec_cmd("uwsm app -s b -- gnome-keyring-daemon --start --components=secrets,ssh,pkcs11")
    -- O pacote não põe o binário no PATH; ele vem como serviço systemd de usuário.
    hl.exec_cmd("systemctl --user start hyprpolkitagent.service")

    -- Aplica wallpaper padrão se ainda não houver nenhum configurado
    hl.exec_cmd([[[ -d "$HOME/.cache/caelestia/wallpapers" ] || ([ -f "$HOME/Pictures/Wallpapers/default.jpg" ] && uwsm app -s b -- caelestia wallpaper set "$HOME/Pictures/Wallpapers/default.jpg")]])

    -- A barra, notificações e launcher do Caelestia começam com a sessão.
    hl.exec_cmd("uwsm app -s b -- caelestia shell start -d")
    -- Gerenciamento automático de monitor virtual ao desconectar monitor físico
    hl.exec_cmd("uwsm app -s b -- ~/.config/hypr/scripts/auto-virtual-display.sh")
    -- Compacta workspaces numéricos quando o fechamento da última janela cria um vazio
    hl.exec_cmd("uwsm app -s b -- ~/.config/hypr/scripts/workspace-compactor.sh")
    -- Gestos de touchscreen (borda ou 3 dedos trocam de workspace); fica inativo sem touch
    hl.exec_cmd("uwsm app -s b -- ~/.config/hypr/scripts/touch-gestures.py")
    -- Cursor sempre visível com mouse conectado; some ao tocar só se não houver mouse
    hl.exec_cmd("uwsm app -s b -- ~/.config/hypr/scripts/pointer-presence.py")
    -- Abre o teclado virtual sozinho ao tocar num campo de texto
    hl.exec_cmd("uwsm app -s b -- willos-keyboard watch")
    -- Histórico de área de transferência (cliphist)
    hl.exec_cmd("uwsm app -s b -- wl-paste --watch cliphist store")
    hl.exec_cmd("uwsm app -s b -- wl-paste --type image --watch cliphist store")
end)

---------------------
---- ATALHOS --------
---------------------

local mainMod = "SUPER"
local browser = "uwsm app -- firefox"
local filemanager = "uwsm app -- openxplorer"
local terminal = "uwsm app -- kitty"
local taskmanager = "uwsm app -- missioncenter"
local scripts = "~/.config/hypr/scripts/"

local function key(...)
    return table.concat({ ... }, " + ")
end

local exec = hl.dsp.exec_cmd

hl.bind(key(mainMod, "Return"), exec(terminal))
hl.bind(key(mainMod, "Escape"), exec(taskmanager))
hl.bind(key(mainMod, "B"), exec(browser))
hl.bind(key(mainMod, "E"), exec(filemanager))
hl.bind(key(mainMod, "L"), exec(scripts .. "lock-with-dpms.sh"))
-- hl.bind(key(mainMod, "M"), exec(scripts .. [[toggle-special.sh music 'Spotify|spotify' 'spotify']]))
hl.bind(key(mainMod, "W"), exec(scripts .. [[toggle-special.sh communication 'com\.rtosta\.zapzap|zapzap' 'zapzap']]))
hl.bind(key(mainMod, "K"), exec(scripts .. [[toggle-special.sh passwords 'betterkeepass-desktop|BetterKeePass' 'betterkeepass-desktop']]))
hl.bind(key(mainMod, "SHIFT", "K"), exec("willos-keyboard toggle"))  -- teclado virtual
local pendingClose = {}
local closeWorkspace = "special:willos-pending-close"
local closeDelay = 10000  -- ms em que META+A ainda desfaz o fechamento
local closeGrace = 2000   -- ms para o app fechar antes de a janela reaparecer

local function restorePending(entry)
    local window = entry.window
    if not window.mapped or window.workspace.name ~= closeWorkspace then return false end

    local result = hl.dispatch(hl.dsp.window.move({
        window = entry.selector, workspace = entry.workspace, follow = false,
    }))
    if result.ok and entry.pinned then
        hl.dispatch(hl.dsp.window.pin({ window = entry.selector, action = "set" }))
    end
    return result.ok
end

local function pendingIndex(selector)
    for index, entry in ipairs(pendingClose) do
        if entry.selector == selector then return index end
    end
end

-- O app não fechou (ex.: "salvar alterações?"): devolve a janela e os diálogos
-- que ele tenha aberto no workspace oculto para que fiquem acessíveis.
local function revealUnclosed(entry)
    restorePending(entry)
    for _, window in ipairs(hl.get_windows({ workspace = closeWorkspace })) do
        local selector = "address:" .. window.address
        if window.pid == entry.pid and not pendingIndex(selector) then
            hl.dispatch(hl.dsp.window.move({
                window = selector, workspace = entry.workspace, follow = false,
            }))
        end
    end
end

local function deferClose()
    local window = hl.get_active_window()
    if not window or window.workspace.name == closeWorkspace then return end

    local entry = {
        window = window,
        selector = "address:" .. window.address,
        workspace = window.workspace.special and window.workspace.name
            or (window.workspace.id > 0 and tostring(window.workspace.id) or "name:" .. window.workspace.name),
        pinned = window.pinned,
        pid = window.pid,
    }
    if entry.pinned then
        hl.dispatch(hl.dsp.window.pin({ window = entry.selector, action = "unset" }))
    end
    local result = hl.dispatch(hl.dsp.window.move({
        window = entry.selector, workspace = closeWorkspace, follow = false,
    }))
    if not result.ok then
        if entry.pinned then
            hl.dispatch(hl.dsp.window.pin({ window = entry.selector, action = "set" }))
        end
        return
    end

    pendingClose[#pendingClose + 1] = entry
    hl.timer(function()
        if pendingClose[pendingIndex(entry.selector)] ~= entry then return end  -- desfeito com META+A

        -- Fecha ainda oculta: trazê-la de volta antes faria a janela piscar na tela.
        hl.dispatch(hl.dsp.window.close({ window = entry.selector }))
        hl.timer(function()
            local index = pendingIndex(entry.selector)
            if pendingClose[index] ~= entry then return end
            table.remove(pendingClose, index)
            revealUnclosed(entry)
        end, { timeout = closeGrace, type = "oneshot" })
    end, { timeout = closeDelay, type = "oneshot" })
end

local function undoClose()
    while #pendingClose > 0 do
        local entry = table.remove(pendingClose)
        if restorePending(entry) then
            hl.dispatch(hl.dsp.focus({ window = entry.selector }))
            return
        end
    end
end

hl.bind(key(mainMod, "Q"), deferClose, { description = "Fechar janela após 10 segundos" })
hl.bind(key(mainMod, "A"), undoClose, { description = "Desfazer fechamento de janela" })

hl.on("config.unload", function()
    for _, entry in ipairs(pendingClose) do restorePending(entry) end
end)
hl.bind(key(mainMod, "F"), hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(key(mainMod, "ALT", "F"), hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(key(mainMod, "T"), hl.dsp.window.float({ action = "toggle" }))
hl.bind(key(mainMod, "P"), hl.dsp.window.pin({ action = "toggle" }))
hl.bind(key(mainMod, "J"), hl.dsp.layout("togglesplit"))
hl.bind(key(mainMod, "SHIFT", "Return"), hl.dsp.window.swap({ next = true }))

local directions = { left = "left", right = "right", up = "up", down = "down" }
for k, dir in pairs(directions) do
    hl.bind(key(mainMod, k), hl.dsp.focus({ direction = dir }))
    hl.bind(key(mainMod, "SHIFT", k), hl.dsp.window.move({ direction = dir }))
end

hl.bind(key(mainMod, "CONTROL", "left"), hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
hl.bind(key(mainMod, "CONTROL", "right"), hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true })
hl.bind(key(mainMod, "CONTROL", "up"), hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
hl.bind(key(mainMod, "CONTROL", "down"), hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true })

-- Mover/redimensionar com o mouse
hl.bind(key(mainMod, "mouse:272"), hl.dsp.window.drag(), { mouse = true })
hl.bind(key(mainMod, "mouse:273"), hl.dsp.window.resize(), { mouse = true })
hl.bind(key(mainMod, "Z"), hl.dsp.window.drag(), { mouse = true })
hl.bind(key(mainMod, "X"), hl.dsp.window.resize(), { mouse = true })

-- Navegação e movimentação de workspaces com o Scroll do Mouse
hl.bind(key(mainMod, "mouse_down"), hl.dsp.focus({ workspace = "m+1" }))
hl.bind(key(mainMod, "mouse_up"), hl.dsp.focus({ workspace = "m-1" }))
hl.bind(key(mainMod, "SHIFT", "mouse_down"), hl.dsp.window.move({ workspace = "m+1" }))
hl.bind(key(mainMod, "SHIFT", "mouse_up"), hl.dsp.window.move({ workspace = "m-1" }))

-- Painéis e Gavetas do Caelestia
hl.bind(key(mainMod, "Space"), exec("caelestia shell ipc drawers toggle launcher"))
hl.bind(key(mainMod, "N"), exec("caelestia shell ipc drawers toggle sidebar"))
hl.bind(key(mainMod, "D"), exec("caelestia shell ipc drawers toggle dashboard"))
hl.bind(key(mainMod, "U"), exec("caelestia shell ipc drawers toggle utilities"))
hl.bind(key(mainMod, "V"), exec("caelestia clipboard pick"))
hl.bind(key(mainMod, "SHIFT", "V"), exec("caelestia clipboard delete"))
hl.bind(key(mainMod, "ALT", "Escape"), exec("caelestia shell ipc drawers toggle session"))
hl.bind(key(mainMod, "G"), exec("caelestia shell ipc gameMode toggle"))

-- WillOS Center (rebuild, gerações, pacotes e configurações da máquina)
hl.bind(key(mainMod, "I"), exec("willos-center"))

-- Utilitários e Ferramentas Rápidas
hl.bind(key(mainMod, "period"), exec("caelestia emoji pick"))
hl.bind(key(mainMod, "SHIFT", "C"), exec("caelestia shell ipc picker open"))
hl.bind(key(mainMod, "SHIFT", "R"), exec("caelestia record toggle -c region"))
hl.bind(key(mainMod, "ALT", "C"), exec("caelestia shell ipc idleInhibitor cycle"))
hl.bind(key(mainMod, "SHIFT", "D"), exec("caelestia shell ipc notifs toggleDnd"))
hl.bind(key(mainMod, "ALT", "W"), exec("caelestia wallpaper random"))
-- Painel de sugestões exibido em workspaces vazios (mostrar/ocultar)
hl.bind(key(mainMod, "ALT", "H"), exec("caelestia shell ipc emptyWorkspace toggle"))
hl.bind(key(mainMod, "ALT", "G"), exec(scripts .. "toggle-glass-shader.sh"))

-- Capturas de Tela
local regionShot = [[uwsm app -- sh -c 'grim -g "$(slurp)" - | satty --filename - --copy-command wl-copy']]
hl.bind("Print", exec(regionShot))
hl.bind(key("SHIFT", "Print"), exec("uwsm app -- caelestia screenshot -c"))
hl.bind(key(mainMod, "SHIFT", "S"), exec(regionShot))

-- Workspace especial compartilhado para janelas escolhidas pelo usuário.
hl.bind(key(mainMod, "apostrophe"), hl.dsp.workspace.toggle_special("scratchpad"))
hl.bind(key(mainMod, "SHIFT", "apostrophe"), hl.dsp.window.move({ workspace = "special:scratchpad" }))

-- Workspaces independentes por monitor (1..10 na tela focada, 0 = 10).
-- META+SHIFT+número move apenas a janela focada para o destino.
for i = 1, 10 do
    local k = tostring(i % 10)
    hl.bind(key(mainMod, k), exec(scripts .. "workspace.sh switch " .. i))
    hl.bind(key(mainMod, "SHIFT", k), exec(scripts .. "workspace.sh move " .. i))
end

-- Segure META+SHIFT+TAB e pressione o número para inserir a janela,
-- deslocando os workspaces ocupados. Soltar Tab, Shift ou Meta sai do modo.
hl.bind(key(mainMod, "SHIFT", "Tab"), hl.dsp.submap("workspace-insert"))
hl.define_submap("workspace-insert", function()
    -- O workspace especial não participa da ordenação numérica.
    hl.bind(key(mainMod, "SHIFT", "apostrophe"), hl.dsp.window.move({ workspace = "special:scratchpad" }))
    for i = 1, 10 do
        hl.bind(key(mainMod, "SHIFT", tostring(i % 10)), exec(scripts .. "workspace.sh insert " .. i))
    end
    for _, k in ipairs({ "Tab", "Shift_L", "Shift_R", "Super_L", "Super_R" }) do
        hl.bind(k, hl.dsp.submap("reset"), { release = true, ignore_mods = true })
    end
    hl.bind("Escape", hl.dsp.submap("reset"), { ignore_mods = true })
    hl.bind("catchall", hl.dsp.submap("reset"), { ignore_mods = true })
end)

-- Controle de áudio e multimídia (Knob de Volume / Teclas de Mídia)
local volUp = "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"
local volDown = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
local muteSink = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"
local muteSource = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"

hl.bind("XF86AudioRaiseVolume", exec(volUp), { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", exec(volDown), { repeating = true, locked = true })
hl.bind("XF86AudioMute", exec(muteSink), { locked = true })
hl.bind("XF86AudioMicMute", exec(muteSource), { locked = true })
hl.bind("XF86AudioPlay", exec("caelestia shell ipc mpris playPause"), { locked = true })
hl.bind("XF86AudioNext", exec("caelestia shell ipc mpris next"), { locked = true })
hl.bind("XF86AudioPrev", exec("caelestia shell ipc mpris previous"), { locked = true })
hl.bind("XF86AudioStop", exec("caelestia shell ipc mpris stop"), { locked = true })

-- Atalhos rápidos de Áudio (Volume, Mute, Play/Pause e Troca de Dispositivos)
hl.bind(key(mainMod, "ALT", "mouse_up"), exec(volUp))
hl.bind(key(mainMod, "ALT", "mouse_down"), exec(volDown))
hl.bind(key(mainMod, "ALT", "up"), exec(volUp), { repeating = true })
hl.bind(key(mainMod, "ALT", "down"), exec(volDown), { repeating = true })
hl.bind(key(mainMod, "ALT", "right"), exec("caelestia shell ipc mpris next"), { locked = true })
hl.bind(key(mainMod, "ALT", "left"), exec("caelestia shell ipc mpris previous"), { locked = true })
hl.bind(key(mainMod, "ALT", "Backspace"), exec(muteSink), { locked = true })
hl.bind(key(mainMod, "ALT", "M"), exec(muteSource), { locked = true })
hl.bind(key(mainMod, "ALT", "P"), exec("caelestia shell ipc mpris playPause"), { locked = true })
hl.bind(key(mainMod, "ALT", "O"), exec("caelestia shell ipc audio cycleOutput"))
hl.bind(key(mainMod, "ALT", "I"), exec(scripts .. "cycle-audio-source.sh"))

-- Controle de brilho (Caelestia)
hl.bind("XF86MonBrightnessUp", exec("caelestia shell ipc brightness set +5%"), { repeating = true, locked = true })
hl.bind("XF86MonBrightnessDown", exec("caelestia shell ipc brightness set 5%-"), { repeating = true, locked = true })

-- Zoom do desktop / Lupa de tela (entre 1.0 e 3.0, passo 0.2)
local function zoomBy(delta)
    return function()
        local current = tonumber(hl.get_config("cursor.zoom_factor")) or 1.0
        local target = math.max(1.0, math.min(3.0, current + delta))
        hl.config({ cursor = { zoom_factor = target } })
    end
end
hl.bind(key(mainMod, "equal"), zoomBy(0.2), { repeating = true })
hl.bind(key(mainMod, "minus"), zoomBy(-0.2), { repeating = true })
hl.bind(key(mainMod, "CONTROL", "0"), function() hl.config({ cursor = { zoom_factor = 1.0 } }) end)

----------------------------
---- REGRAS DE JANELAS -----
----------------------------

local function rule(match, effects)
    effects.match = match
    hl.window_rule(effects)
end

-- Workspaces especiais
-- rule({ class = [[^(Spotify|spotify)$]] }, { workspace = "special:music silent" })
rule({ class = [[^(zapzap|com\.rtosta\.zapzap)$]] }, { workspace = "special:communication silent" })
rule({ class = [[^(org\.telegram\.desktop|telegramdesktop)$]] }, { workspace = "special:communication silent" })
rule({ class = [[^(discord|vesktop|WebCord)$]] }, { workspace = "special:communication silent" })
rule({ class = [[^(Betterkeepass-desktop|betterkeepass-desktop|BetterKeePass)$]] }, { workspace = "special:passwords silent" })

-- Gerenciador de arquivos, portais e utilitários
rule({ class = [[^(com\.gabm\.satty)$]] }, { float = true, center = true })
rule({ class = [[^(org\.kde\.kdialog)$]] }, { float = true })
rule({ class = [[^(xdg-desktop-portal-kde|org\.freedesktop\.impl\.portal\.desktop\.kde|xdg-desktop-portal-gtk)$]] },
    { float = true, size = "1100 750", center = true })
rule({ class = [[^(hyprpolkitagent|org\.kde\.polkit-kde-authentication-agent-1)$]] }, { float = true, center = true, pin = true })
rule({ class = [[^(willos-center)$]] }, { float = true, size = "1240 800", center = true })
rule({ class = [[^(willos-askpass)$]] }, { float = true, center = true, pin = true })

-- NUX QuickTone (Wine/Bottles: oculta janelas de sombra/borda fantasmas)
rule({ class = [[^(steam_proton|quicktone\.exe)$]], title = [[^$]] }, { move = "-9999 -9999", opacity = "0.0 0.0" })
rule({ class = [[^(steam_proton|quicktone\.exe)$]], title = [[^(QuickTone)$]] }, { float = true })

-- SCRCPY (flutuante e fixo em todos os workspaces)
rule({ class = [[^(\.?scrcpy.*)$]] }, { float = true, pin = true })

-- Regras de Camada - Liquid Glass para o Caelestia Shell
hl.layer_rule({ match = { namespace = "caelestia-drawers" }, blur = true, ignore_alpha = 0.45 })
hl.layer_rule({ match = { namespace = "quickshell" }, blur = true, ignore_alpha = 0.45 })
