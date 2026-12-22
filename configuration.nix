{ config, pkgs, lib, inputs, ... }:

let
  local = config.willos.local;
  willosctl = pkgs.callPackage ./pkgs/willosctl {};
  willosCenter = pkgs.callPackage ./pkgs/willos-center {
    inherit willosctl;
    quickshell = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;
  };
in
{
  imports = [
    ./modules/local-settings.nix
    ./modules/gpu.nix
    ./modules/auto-sync.nix
    ./modules/sunshine.nix
    ./modules/willos-center.nix
    ./modules/apps.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 3;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "ntfs" ];

  # Otimização de rede para fibra Gigabit e peers de alta latência (TCP BBR + buffers)
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.core.rmem_max" = 16777216;
    "net.core.wmem_max" = 16777216;
    "net.ipv4.tcp_rmem" = "4096 131072 16777216";
    "net.ipv4.tcp_wmem" = "4096 65536 16777216";
    "net.core.netdev_max_backlog" = 4096;
  };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  networking.hostName = lib.mkDefault "willos";
  networking.networkmanager.enable = true;
  networking.firewall = {
    enable = true;
    checkReversePath = "loose";
    trustedInterfaces = [ "tailscale0" ];
    # 21118: RustDesk/serviço existente | 20167: qBittorrent (TCP/uTP/DHT) | 1900: UPnP/SSDP
    allowedTCPPorts = [ 21118 20167 ];
    allowedUDPPorts = [ 21118 20167 1900 ];
    # Permite respostas unicast de descoberta UPnP/SSDP vindas do roteador local
    extraCommands = ''
      iptables -A nixos-fw -p udp --sport 1900 -s 10.0.0.0/8 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --sport 1900 -s 192.168.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --sport 1900 -s 172.16.0.0/12 -j nixos-fw-accept
    '';
  };

  # Habilita o serviço Tailscale
  services.tailscale.enable = true;
  time.timeZone = local.timeZone;

  # Habilita execução de binários não-nix pré-compilados
  programs.nix-ld.enable = true;

  i18n.defaultLocale = local.locale;
  i18n.extraLocaleSettings = lib.genAttrs [
    "LC_ADDRESS"
    "LC_IDENTIFICATION"
    "LC_MEASUREMENT"
    "LC_MONETARY"
    "LC_NAME"
    "LC_NUMERIC"
    "LC_PAPER"
    "LC_TELEPHONE"
    "LC_TIME"
  ] (_: local.locale);

  services.xserver.xkb.layout = local.xkbLayout;
  console.keyMap = local.consoleKeyMap;

  # Ativa o NumLock nos TTYs/consoles virtuais durante a inicialização
  systemd.services.numLockOnTty = {
    description = "Ativar NumLock nos TTYs";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = pkgs.writeShellScript "numlock-on-tty" ''
        for tty in /dev/tty[1-6]; do
          ${pkgs.kbd}/bin/setleds -D +num < "$tty" 2>/dev/null || true
        done
      '';
      Type = "oneshot";
    };
  };

  # /dev/uinput acessível ao grupo `uinput`: o teclado virtual do WillOS (e o
  # Sunshine) injetam teclas por ele.
  hardware.uinput.enable = true;

  users.users.${local.username} = {
    isNormalUser = true;
    description = local.fullName;
    home = local.homeDirectory;
    extraGroups = [ "networkmanager" "wheel" "i2c" "docker" "uinput" "input" ];
    shell = pkgs.fish;
  };

  programs.fish.enable = true;

  nixpkgs.config.allowUnfree = true;
  nix = {
    settings = {
      experimental-features = [ "nix-command" "flakes" ];
      auto-optimise-store = true;
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };
  };

  # Sessão Wayland com integração systemd; o Caelestia é iniciado pelo Hyprland.
  programs.hyprland = {
    enable = true;
    withUWSM = true;
    xwayland.enable = true;
  };
  programs.hyprlock.enable = true;

  # Evita que a terminação de um processo filho por OOM encerre toda a sessão do Hyprland
  systemd.user.services."wayland-wm@" = {
    serviceConfig = {
      OOMPolicy = "continue";
    };
  };

  # Swap comprimido em RAM (zram) com 50% da RAM + swapfile de emergência em disco (16 GB)
  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
    priority = 10;
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16 * 1024; # 16 GB
      priority = 1;
    }
  ];

  # Proteção proativa contra travamentos por falta de memória
  services.earlyoom = {
    enable = true;
    freeMemThreshold = 5;
    freeSwapThreshold = 10;
    enableNotifications = true;
  };

  programs.dconf.enable = true;
  # Gravador de tela acelerado por GPU (utilizado pelo Caelestia Shell)
  # Configura wrappers com cap_sys_admin para capturar a tela via KMS sem necessitar de root/pkexec
  programs.gpu-screen-recorder.enable = true;

  security.polkit.enable = true;
  services.gvfs.enable = true;
  services.udisks2.enable = true;
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;

  # Habilita o daemon GNOME Keyring e integração PAM para desbloqueio automático no login
  services.gnome.gnome-keyring.enable = true;
  programs.seahorse.enable = true;
  security.pam.services.sddm.enableGnomeKeyring = true;
  security.pam.services.login.enableGnomeKeyring = true;
  security.pam.services.hyprlock.enableGnomeKeyring = true;
  services.pipewire = {
    enable = true;
    pulse.enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
  };
  hardware.i2c.enable = true;

  # Docker. Máquinas virtuais (libvirt/virt-manager) e Steam são apps Global:
  # ficam em apps.json e são configurados por modules/apps.nix.
  virtualisation.docker = {
    enable = true;
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };

  # Desativação completa de suspensão, hibernação e sleep no nível do sistema
  systemd.targets.sleep.enable = false;
  systemd.targets.suspend.enable = false;
  systemd.targets.hibernate.enable = false;
  systemd.targets.hybrid-sleep.enable = false;

  # Desativa ações automáticas de economia de energia e suspensão do systemd-logind
  services.logind.settings.Login = {
    HandleSuspendKey = "ignore";
    HandleHibernateKey = "ignore";
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
    IdleAction = "ignore";
  };

  # Habilita suporte a Bluetooth
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = true;
      };
      Policy = {
        AutoEnable = "true";
      };
    };
  };
  services.blueman.enable = true;

  # Servidor OpenSSH (sshd)
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = true;
      PermitRootLogin = "no";
    };
    openFirewall = true;
  };

  # Servidor Ollama para execução local de LLMs com aceleração de hardware (Vulkan)
  # Desativado no boot para economizar memória; inicie manualmente quando precisar.
  services.ollama = {
    enable = false;
    package = pkgs.ollama-vulkan;
  };


  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.kdePackages.xdg-desktop-portal-kde
      pkgs.xdg-desktop-portal-gtk
    ];
    config = {
      common = {
        default = [ "gtk" ];
      };
      hyprland = {
        default = [ "hyprland" "gtk" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "io.winspace.Development" "kde" ];
      };
    };
  };

  services.displayManager = {
    sddm = {
      enable = true;
      wayland.enable = true;
      theme = "sddm-astronaut-theme";
      extraPackages = with pkgs.kdePackages; [
        qtsvg
        qtmultimedia
        qtvirtualkeyboard
      ];
    };
    autoLogin = {
      enable = true;
      user = local.username;
    };
    defaultSession = "hyprland-uwsm";
  };

  # Permite que serviços como root (ex.: willos-auto-sync) leiam o repositório do usuário no Nix/libgit2.
  programs.git = {
    enable = true;
    config.safe.directory = "*";
  };

  # Núcleo do sistema. Apps comuns ficam em apps.json (Global), editável pelo WillOS Center.
  environment.systemPackages = with pkgs; [
    hyprpolkitagent
    gitFull
    libsecret
    wget
    curl
    efibootmgr
    kitty
    fish
    wl-clipboard
    fuzzel
    grim
    slurp
    satty
    brightnessctl
    ddcutil
    playerctl
    networkmanagerapplet
    material-symbols
    nerd-fonts.caskaydia-cove
    bibata-cursors
    sddm-astronaut
    # O fork executa scripts Python (processos, estatísticas de uso, limites, calendário) e o
    # `file` (prateleira), mas não os declara no pacote; sem isto essas partes falham.
    ((inputs.caelestia-shell.packages.${pkgs.stdenv.hostPlatform.system}.with-cli.override {
      extraRuntimeDeps = with pkgs; [ python3 file ];
    }).overrideAttrs (old: {
      patches = (old.patches or []) ++ [
        ./patches/caelestia-shell-lockscreen-media.patch
        ./patches/caelestia-shell-lock-mute.patch
        ./patches/caelestia-shell-willos-logo.patch
        ./patches/caelestia-shell-empty-workspace.patch
      ];
    }))
    (pkgs.writeShellScriptBin "caelestia-lock-audio" (builtins.readFile ./dotfiles/hypr/scripts/caelestia-lock-audio.sh))
    # Os atalhos Super+L e Super+Space usam o executável `caelestia`.
    # `with-cli` fornece o shell, mas não instala esse cliente de controle.
    inputs.caelestia-cli.packages.${pkgs.stdenv.hostPlatform.system}.default
    # WillOS Center: central de controle nativa (Super+I) e seu backend.
    willosCenter
    willosctl
    (pkgs.writeShellScriptBin "rebuild" ''
      for p in "$WILLOS_REPO/scripts/rebuild.sh" "$HOME/willos/scripts/rebuild.sh" "$HOME/WillOS/scripts/rebuild.sh" "$HOME/.config/scripts/rebuild.sh"; do
        if [ -f "$p" ]; then
          exec bash "$p" "$@"
        fi
      done
      echo "❌ Script de rebuild não encontrado; confira willos.local.repositoryDirectory." >&2
      exit 1
    '')
  ];

  # Serviço do Cloudflare Tunnel (Inicia automaticamente apenas se o arquivo de token existir)
  systemd.services.cloudflared = {
    description = "Cloudflare Tunnel Daemon";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      ConditionPathExists = [
        "|/etc/cloudflared.env"
        "|${local.homeDirectory}/.config/cloudflared/tunnel.env"
      ];
    };
    serviceConfig = {
      EnvironmentFile = [
        "-/etc/cloudflared.env"
        "-${local.homeDirectory}/.config/cloudflared/tunnel.env"
      ];
      ExecStart = "${pkgs.cloudflared}/bin/cloudflared tunnel --no-autoupdate run";
      Restart = "always";
      RestartSec = "10s";
    };
  };

  fonts = {
    packages = with pkgs; [
      material-symbols
      nerd-fonts.caskaydia-cove
      inputs.apple-fonts.packages.${pkgs.stdenv.hostPlatform.system}.sf-pro
      inputs.apple-fonts.packages.${pkgs.stdenv.hostPlatform.system}.sf-mono-nerd
    ];
    fontconfig = {
      enable = true;
      defaultFonts = {
        sansSerif = [ "SF Pro Display" "SF Pro Text" "DejaVu Sans" ];
        serif = [ "New York" "DejaVu Serif" ];
        monospace = [ "SF Mono" "CaskaydiaCove Nerd Font" "monospace" ];
        emoji = [ "Noto Color Emoji" ];
      };
    };
  };

  environment.sessionVariables = {
    XCURSOR_THEME = "Bibata-Modern-Ice";
    XCURSOR_SIZE = "24";
    HYPRCURSOR_THEME = "Bibata-Modern-Ice";
    HYPRCURSOR_SIZE = "24";
    TERMINAL = "kitty";
    WILLOS_REPO = local.repositoryDirectory;
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };

  system.stateVersion = "26.05";
}
