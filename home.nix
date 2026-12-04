{ config, pkgs, lib, inputs, localSettings, ... }:

{
  systemd.user.services.agent-proxy = {
    Unit = {
      Description = "Agent Proxy";
      After = [ "network.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = pkgs.writeShellScript "agent-proxy-service-runner" ''
        if [ -f "$HOME/Documents/projetos/pessoal/agent-proxy/src/server.js" ]; then
          exec ${pkgs.nodejs}/bin/node "$HOME/Documents/projetos/pessoal/agent-proxy/src/server.js"
        else
          exec ${pkgs.nodejs}/bin/node ${inputs.agent-proxy}/src/server.js
        fi
      '';
      Restart = "always";
      RestartSec = 3;
      Environment = [
        "NODE_ENV=production"
        "AGENT_PROXY_PORT=8080"
      ];
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.username = localSettings.username;
  home.homeDirectory = localSettings.homeDirectory;
  home.stateVersion = "26.05";

  # Núcleo do usuário (temas, integração KDE, utilitários do desktop).
  # Apps comuns ficam em apps.json (Global), editável pelo WillOS Center.
  home.packages = with pkgs; [
    papirus-icon-theme
    papirus-folders
    kora-icon-theme
    whitesur-icon-theme
    hunspell
    hunspellDicts.pt_BR
    kdePackages.breeze
    kdePackages.breeze-icons
    kdePackages.qqc2-desktop-style
    kdePackages.qtsvg
    kdePackages.kimageformats
    kdePackages.kio-extras
    kdePackages.kio-admin
    kdePackages.kdegraphics-thumbnailers
    kdePackages.ffmpegthumbs
    (pkgs.callPackage ./pkgs/win11-icon-theme.nix {}) # Ícones estilo Windows 11 (Dolphin)
    (pkgs.callPackage ./pkgs/selawik.nix {}) # Fonte livre da Microsoft no estilo Segoe UI (Dolphin)
    (pkgs.callPackage ./pkgs/sigma-file-manager.nix {}) # Gerenciador de arquivos em teste
    (pkgs.callPackage ./pkgs/openxplorer.nix {}) # Explorer do Windows 11 para Linux (em teste)
    adw-gtk3
    libnotify
    (pkgs.writeShellScriptBin "agent-proxy-server" ''
      if [ -f "$HOME/Documents/projetos/pessoal/agent-proxy/src/server.js" ]; then
        exec ${pkgs.nodejs}/bin/node "$HOME/Documents/projetos/pessoal/agent-proxy/src/server.js" "$@"
      else
        exec ${pkgs.nodejs}/bin/node ${inputs.agent-proxy}/src/server.js "$@"
      fi
    '')
    (pkgs.writeShellScriptBin "agent-proxy" ''
      if [ -f "$HOME/Documents/projetos/pessoal/agent-proxy/bin/agent-proxy" ]; then
        exec ${pkgs.bash}/bin/bash "$HOME/Documents/projetos/pessoal/agent-proxy/bin/agent-proxy" "$@"
      else
        exec ${pkgs.bash}/bin/bash ${inputs.agent-proxy}/bin/agent-proxy "$@"
      fi
    '')
    jq
    xdg-user-dirs
    cliphist
    wl-clipboard
    fuzzel
    libsecret
  ];

  # Variáveis de sessão do usuário
  home.sessionVariables = {
    BROWSER = "firefox";
    DEFAULT_BROWSER = "${pkgs.firefox}/bin/firefox";
    FILEMANAGER = "dolphin";
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
    GTK_USE_PORTAL = "1";
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };

  # Configuração Qt para integração visual nativa com Caelestia
  qt = {
    enable = true;
    platformTheme.name = "kde";
    style.name = "breeze";
  };

  # Configuração GTK declarativa com Dark Mode harmonizado ao WhiteSur e Caelestia
  gtk = {
    enable = true;
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "WhiteSur-dark";
      package = pkgs.whitesur-icon-theme;
    };
    cursorTheme = {
      name = "Bibata-Modern-Ice";
      size = 24;
    };
    font = {
      name = "SF Pro Display";
      size = 11;
    };
    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
    };
    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
    };
    gtk3.bookmarks = [
      "file://${config.home.homeDirectory}/Documents Documents"
      "file://${config.home.homeDirectory}/Downloads Downloads"
      "file://${config.home.homeDirectory}/Pictures Pictures"
      "file://${config.home.homeDirectory}/Music Music"
      "file://${config.home.homeDirectory}/Videos Videos"
      "file://${config.home.homeDirectory}/Projects Projects"
    ];
  };

  # Padronização de chaves dconf para o ecossistema GNOME / GTK
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      gtk-theme = "adw-gtk3-dark";
      icon-theme = "WhiteSur-dark";
      cursor-theme = "Bibata-Modern-Ice";
      cursor-size = 24;
      font-name = "SF Pro Display 11";
    };
  };

  # Associação de arquivos e protocolos para navegador, mídias e utilitários
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "inode/directory" = "org.kde.dolphin.desktop";
      "text/html" = "firefox.desktop";
      "x-scheme-handler/http" = "firefox.desktop";
      "x-scheme-handler/https" = "firefox.desktop";
      "x-scheme-handler/about" = "firefox.desktop";
      "x-scheme-handler/unknown" = "firefox.desktop";

      # Visualizador de Imagens
      "image/png" = "org.kde.gwenview.desktop";
      "image/jpeg" = "org.kde.gwenview.desktop";
      "image/jpg" = "org.kde.gwenview.desktop";
      "image/gif" = "org.kde.gwenview.desktop";
      "image/webp" = "org.kde.gwenview.desktop";
      "image/bmp" = "org.kde.gwenview.desktop";
      "image/svg+xml" = "org.kde.gwenview.desktop";
      "image/tiff" = "org.kde.gwenview.desktop";

      # Reprodutor de Vídeo
      "video/mp4" = "mpv.desktop";
      "video/mkv" = "mpv.desktop";
      "video/x-matroska" = "mpv.desktop";
      "video/webm" = "mpv.desktop";
      "video/quicktime" = "mpv.desktop";
      "video/x-msvideo" = "mpv.desktop";
      "video/x-flv" = "mpv.desktop";

      # Documentos e PDFs
      "application/pdf" = "org.kde.okular.desktop";
      "application/epub+zip" = "org.kde.okular.desktop";

      # Arquivos Compactados
      "application/zip" = "org.kde.ark.desktop";
      "application/x-tar" = "org.kde.ark.desktop";
      "application/x-compressed-tar" = "org.kde.ark.desktop";
      "application/x-bzip-compressed-tar" = "org.kde.ark.desktop";
      "application/x-xz-compressed-tar" = "org.kde.ark.desktop";
      "application/x-7z-compressed" = "org.kde.ark.desktop";
      "application/x-rar" = "org.kde.ark.desktop";
    };
  };

  # Padronização declarativa de diretórios de usuário XDG
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
    desktop = "${config.home.homeDirectory}/Desktop";
    documents = "${config.home.homeDirectory}/Documents";
    download = "${config.home.homeDirectory}/Downloads";
    music = "${config.home.homeDirectory}/Music";
    pictures = "${config.home.homeDirectory}/Pictures";
    videos = "${config.home.homeDirectory}/Videos";
    templates = "${config.home.homeDirectory}/Templates";
    publicShare = "${config.home.homeDirectory}/Public";
    extraConfig = {
      XDG_PROJECTS_DIR = "${config.home.homeDirectory}/Projects";
    };
  };

  # Serviço do Syncthing em segundo plano para o usuário
  services.syncthing = {
    enable = true;
  };



  xdg.configFile."hypr/hyprland.conf" = {
    force = true;
    text = builtins.replaceStrings
      [ "@WILLOS_MONITORS@" "@WILLOS_XKB_LAYOUT@" ]
      [ "source = ~/.config/hypr/monitors.conf" localSettings.xkbLayout ]
      (builtins.readFile ./dotfiles/hypr/hyprland.conf);
  };
  xdg.configFile."hypr/hyprlock.conf" = {
    force = true;
    text = builtins.replaceStrings
      [ "@WILLOS_LOCALE@" ]
      [ localSettings.locale ]
      (builtins.readFile ./dotfiles/hypr/hyprlock.conf);
  };
  # Desliga DPMS somente após um minuto de sessão bloqueada. `on-timeout` e
  # `on-resume` ficam no mesmo listener para a primeira entrada religar as telas.
  xdg.configFile."hypr/hypridle.conf".text = ''
    listener {
      timeout = 60
      condition_cmd = caelestia shell lock isLocked 2>/dev/null | grep -qx true
      on-timeout = hyprctl dispatch dpms off
      on-resume = hyprctl dispatch dpms on
    }
  '';
  xdg.configFile."hypr/scripts/lock-with-dpms.sh" = { source = ./dotfiles/hypr/scripts/lock-with-dpms.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/caelestia-lock-audio.sh" = { source = ./dotfiles/hypr/scripts/caelestia-lock-audio.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/auto-virtual-display.sh" = { source = ./dotfiles/hypr/scripts/auto-virtual-display.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/workspace-compactor.sh" = { source = ./dotfiles/hypr/scripts/workspace-compactor.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/workspace.sh" = { source = ./dotfiles/hypr/scripts/workspace.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/move-windows.sh" = { source = ./dotfiles/hypr/scripts/move-windows.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/toggle-special.sh" = { source = ./dotfiles/hypr/scripts/toggle-special.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/cycle-audio-source.sh" = { source = ./dotfiles/hypr/scripts/cycle-audio-source.sh; force = true; executable = true; };
  xdg.configFile."hypr/scripts/toggle-glass-shader.sh" = { source = ./dotfiles/hypr/scripts/toggle-glass-shader.sh; force = true; executable = true; };
  xdg.configFile."hypr/shaders/liquid_glass.frag" = { source = ./dotfiles/hypr/shaders/liquid_glass.frag; force = true; };
  xdg.configFile."kitty/kitty.conf" = { source = ./dotfiles/kitty/kitty.conf; force = true; };
  xdg.configFile."caelestia/shell.json" = { source = ./dotfiles/caelestia/shell.json; force = true; };
  xdg.configFile."caelestia/cli.json" = { source = ./dotfiles/caelestia/cli.json; force = true; };
  xdg.configFile."caelestia/sync-kde.sh" = { source = ./dotfiles/caelestia/sync-kde.sh; force = true; executable = true; };
  xdg.configFile."fish/config.fish" = { source = ./dotfiles/fish/config.fish; force = true; };
  xdg.configFile."scripts/rebuild.sh" = { source = ./scripts/rebuild.sh; force = true; executable = true; };
  xdg.configFile."scripts/check-app-updates.sh" = { source = ./scripts/check-app-updates.sh; force = true; executable = true; };
  xdg.configFile."fastfetch/config.jsonc" = { source = ./dotfiles/fastfetch/config.jsonc; force = true; };
  xdg.configFile."fastfetch/tux.png" = { source = ./dotfiles/fastfetch/tux.png; force = true; };
  xdg.configFile."fastfetch/tux.txt" = { source = ./dotfiles/fastfetch/tux.txt; force = true; };
  xdg.configFile."fastfetch/glados.txt" = { source = ./dotfiles/fastfetch/glados.txt; force = true; };
  xdg.configFile."fastfetch/aperture.txt" = { source = ./dotfiles/fastfetch/aperture.txt; force = true; };
  xdg.configFile."fastfetch/willos.txt" = { source = ./dotfiles/fastfetch/willos.txt; force = true; };
  xdg.configFile."fastfetch/willos.png" = { source = ./dotfiles/fastfetch/willos.png; force = true; };
  xdg.configFile."fuzzel/fuzzel.ini" = { source = ./dotfiles/fuzzel/fuzzel.ini; force = true; };
  xdg.configFile."cava/config" = { source = ./dotfiles/cava/config; force = true; };
  xdg.configFile."htop/htoprc" = { source = ./dotfiles/htop/htoprc; force = true; };
  xdg.configFile."dolphinrc" = { source = ./dotfiles/dolphin/dolphinrc; force = true; };
  xdg.configFile."wireplumber/wireplumber.conf.d/50-follow-default.conf" = { source = ./dotfiles/wireplumber/wireplumber.conf.d/50-follow-default.conf; force = true; };
  xdg.dataFile."kxmlgui5/dolphin/dolphinui.rc" = { source = ./dotfiles/dolphin/dolphinui.rc; force = true; };

  # Inicializa um arquivo local editável pelo nwg-displays sem sobrescrever os ajustes.
  home.activation.ensureHyprMonitors =
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      monitor_file="${config.xdg.configHome}/hypr/monitors.conf"
      if [ ! -e "$monitor_file" ] && [ ! -L "$monitor_file" ]; then
        run ${pkgs.coreutils}/bin/install -Dm644 \
          ${pkgs.writeText "hyprland-monitors.conf" localSettings.hyprlandMonitors} \
          "$monitor_file"
      fi
    '';

  # Sincronização automática do tema Caelestia para o KDE/Dolphin na ativação
  home.activation.syncKde = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD bash ${config.home.homeDirectory}/.config/caelestia/sync-kde.sh || true
  '';

  # Garante a existência do arquivo de esquema de cores para o Hyprland não falhar no boot
  home.activation.ensureHyprScheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    SCHEME_DIR="${config.home.homeDirectory}/.config/hypr/scheme"
    SCHEME_FILE="$SCHEME_DIR/current.conf"
    mkdir -p "$SCHEME_DIR"
    if [ ! -f "$SCHEME_FILE" ]; then
      cp -f ${./dotfiles/hypr/scheme/default.conf} "$SCHEME_FILE" || true
    fi
  '';

  # Layout estilo Windows 11 Explorer: só o painel Locais à esquerda (árvore, informações e
  # terminal ocultos) e duas barras no topo (mainToolBar + commandBar, ver dolphinui.rc).
  # O blob [State] é um QMainWindow::saveState() gerado com PyQt6; sem ele o Dolphin abre
  # com todos os painéis visíveis.
  home.activation.ensureDolphinState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    STATE_DIR="${config.home.homeDirectory}/.local/state"
    mkdir -p "$STATE_DIR"
    cat << 'EOF' > "$STATE_DIR/dolphinstaterc"
[FilterBar]
caseSensitive=false
filterMode=1

[State]
State=AAAA/wAAAAD9AAAAAwAAAAAAAADmAAAC9PwCAAAAAvsAAAAUAHAAbABhAGMAZQBzAEQAbwBjAGsBAAAALAAAAvQAAAAuAP////sAAAAWAGYAbwBsAGQAZQByAHMARABvAGMAawAAAAAA/////wAAAC4A////AAAAAQAAAAAAAAAA/AIAAAAB+wAAABAAaQBuAGYAbwBEAG8AYwBrAAAAAAD/////AAAALgD///8AAAADAAAAAAAAAAD8AQAAAAH7AAAAGAB0AGUAcgBtAGkAbgBhAGwARABvAGMAawAAAAAA/////wAAAFwA////AAADyQAAAvQAAAAEAAAABAAAAAgAAAAI/AAAAAIAAAACAAAAAQAAABYAbQBhAGkAbgBUAG8AbwBsAEIAYQByAQAAAAD/////AAAAAAAAAAAAAAACAAAAAQAAABQAYwBvAG0AbQBhAG4AZABCAGEAcgEAAAAA/////wAAAAAAAAAA
EOF

    # Visualização global padrão em "Detalhes" com colunas estilo Explorer.
    # Só cria se não existir, para preservar ajustes feitos depois pelo usuário.
    VIEW_DIR="${config.home.homeDirectory}/.local/share/dolphin/view_properties/global"
    if [ ! -f "$VIEW_DIR/.directory" ]; then
      mkdir -p "$VIEW_DIR"
      cat << 'EOF' > "$VIEW_DIR/.directory"
[Dolphin]
SortFoldersFirst=true
Timestamp=2026,12,4,14,0,0.000
Version=4
ViewMode=1
VisibleRoles=Details_text,Details_modificationtime,Details_type,Details_size
EOF
    fi
  '';


  home.pointerCursor = {
    enable = true;
    gtk.enable = true;
    x11.enable = true;
    name = "Bibata-Modern-Ice";
    package = pkgs.bibata-cursors;
    size = 24;
  };

  # Configuração declarativa do Git com GNOME Keyring / Libsecret
  programs.git = {
    enable = true;
    package = pkgs.gitFull;
    settings = {
      credential = {
        helper = "libsecret";
      };
    } // lib.optionalAttrs (localSettings.gitName != "" && localSettings.gitEmail != "") {
      user = {
        name = localSettings.gitName;
        email = localSettings.gitEmail;
      };
    };
  };

  # Permite que o Home Manager gerencie a si mesmo
  programs.home-manager.enable = true;
}
