{ config, lib, pkgs, willosCenterSettings ? {}, betterKeePassRelease ? {}, caelunaDesktopRelease ? {}, ... }:

# Apps da base pública ("Global"), listados em apps.json na raiz do repositório.
#
# O WillOS Center edita esse arquivo (Aplicativos → Remover/Adicionar → Global) e o
# rebuild envia a mudança para todas as máquinas. Cada máquina pode desativar um
# app só para si ("Local") em willos-center.json → apps.disabled.<system|user>,
# arquivo ignorado pelo Git. O núcleo do desktop (Caelestia, fontes, temas…)
# continua em configuration.nix / home.nix e não passa por aqui.

let
  file = ../apps.json;
  global = if builtins.pathExists file then builtins.fromJSON (builtins.readFile file) else {};
  disabled = lib.attrByPath [ "apps" "disabled" ] {} willosCenterSettings;

  # Pacotes próprios do WillOS (pkgs/). Têm prioridade sobre o nixpkgs.
  custom = {
    betterkeepass = pkgs.callPackage ../pkgs/betterkeepass.nix { release = betterKeePassRelease; };
    caeluna-desktop = pkgs.callPackage ../pkgs/caeluna-desktop.nix { release = caelunaDesktopRelease; };
    chatgpt = pkgs.callPackage ../pkgs/chatgpt.nix {};
    grok-bot = pkgs.callPackage ../pkgs/grok-bot.nix {};
    lmstudio = pkgs.callPackage ../pkgs/lmstudio.nix {};
    mysql-workbench = pkgs.callPackage ../pkgs/mysql-workbench.nix {};
    openxplorer = pkgs.callPackage ../pkgs/openxplorer.nix {};
    wacli = pkgs.callPackage ../pkgs/wacli.nix {};
    winbox = pkgs.callPackage ../pkgs/winbox.nix {};
  };

  username = config.willos.local.username;

  # Apps Global que precisam de mais que o pacote (serviço, firewall, grupos,
  # atalho). Quando ativos, aplicam `config` em vez de só instalar o pacote;
  # `package` é o que o Center usa para reconhecer o atalho instalado.
  modular = {
    steam = {
      package = config.programs.steam.package;
      config = {
        programs.steam = {
          enable = true;
          remotePlay.openFirewall = true;
          dedicatedServer.openFirewall = true;
          localNetworkGameTransfers.openFirewall = true;
        };
        # Perfil de desempenho para jogos (Steam/Proton).
        programs.gamemode.enable = true;
      };
    };

    # Máquinas virtuais: KVM/QEMU + libvirt + virt-manager.
    virt-manager = {
      package = config.programs.virt-manager.package;
      config = {
        virtualisation.libvirtd = {
          enable = true;
          qemu = {
            package = pkgs.qemu_kvm;
            runAsRoot = true;
            swtpm.enable = true;
          };
        };
        virtualisation.spiceUSBRedirection.enable = true;
        programs.virt-manager.enable = true;
        users.users.${username}.extraGroups = [ "libvirtd" "kvm" ];
        environment.systemPackages = with pkgs; [ spice spice-gtk spice-protocol virtio-win ];
      };
    };

    # Monitores: edita ~/.config/hypr/monitors.conf.
    nwg-displays = {
      package = pkgs.nwg-displays;
      config.home-manager.users.${username} = {
        home.packages = [ pkgs.nwg-displays ];
        xdg.desktopEntries.nwg-displays = {
          name = "Monitores";
          genericName = "Configuração de monitores";
          comment = "Ajuste a posição, resolução, escala e orientação das telas";
          exec = "${pkgs.nwg-displays}/bin/nwg-displays";
          icon = "nwg-displays";
          terminal = false;
          categories = [ "Settings" "HardwareSettings" ];
          settings.Keywords = "monitores;telas;resolução;escala;displays;monitors;resolution;scale;";
        };
      };
    };
  };

  resolve = name:
    let path = lib.splitString "." name;
    in custom.${name} or (
      if lib.hasAttrByPath path pkgs then lib.getAttrFromPath path pkgs
      else throw "WillOS: o app '${name}' de apps.json não existe no nixpkgs nem em pkgs/.");

  enabled = scope:
    builtins.filter (n: !(builtins.elem n (disabled.${scope} or []))) (global.${scope} or []);

  isModular = n: modular ? ${n};
  enabledModular = builtins.filter isModular (enabled "system" ++ enabled "user");

  packagesFor = scope: map resolve (builtins.filter (n: !isModular n) (enabled scope));

  # Caminho no /nix/store de cada app, para o Center saber quem instalou o quê.
  outPathsFor = scope: lib.listToAttrs (map (n: {
    name = "global:${scope}:${n}";
    value = builtins.unsafeDiscardStringContext (toString (if isModular n then modular.${n}.package else resolve n).outPath);
  }) (enabled scope));
in
{
  options.willos.apps.outPaths = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = {};
    internal = true;
    description = "Mapa <origem>:<escopo>:<nome> → outPath, lido pelo willosctl.";
  };

  config = lib.mkMerge ([
    {
      willos.apps.outPaths = outPathsFor "system" // outPathsFor "user";

      environment.systemPackages = packagesFor "system";

      home-manager.users.${username}.home.packages = packagesFor "user";
    }
  ] ++ map (n: modular.${n}.config) enabledModular);
}
