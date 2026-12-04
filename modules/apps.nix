{ config, lib, pkgs, willosCenterSettings ? {}, ... }:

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
    betterkeepass = pkgs.callPackage ../pkgs/betterkeepass.nix {};
    chatgpt = pkgs.callPackage ../pkgs/chatgpt.nix {};
    grok-bot = pkgs.callPackage ../pkgs/grok-bot.nix {};
    lmstudio = pkgs.callPackage ../pkgs/lmstudio.nix {};
    mysql-workbench = pkgs.callPackage ../pkgs/mysql-workbench.nix {};
    wacli = pkgs.callPackage ../pkgs/wacli.nix {};
    winbox = pkgs.callPackage ../pkgs/winbox.nix {};
  };

  resolve = name:
    let path = lib.splitString "." name;
    in custom.${name} or (
      if lib.hasAttrByPath path pkgs then lib.getAttrFromPath path pkgs
      else throw "WillOS: o app '${name}' de apps.json não existe no nixpkgs nem em pkgs/.");

  enabled = scope:
    builtins.filter (n: !(builtins.elem n (disabled.${scope} or []))) (global.${scope} or []);

  packagesFor = scope: map resolve (enabled scope);

  # Caminho no /nix/store de cada app, para o Center saber quem instalou o quê.
  outPathsFor = scope: lib.listToAttrs (map (n: {
    name = "global:${scope}:${n}";
    value = builtins.unsafeDiscardStringContext (toString (resolve n).outPath);
  }) (enabled scope));
in
{
  options.willos.apps.outPaths = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = {};
    internal = true;
    description = "Mapa <origem>:<escopo>:<nome> → outPath, lido pelo willosctl.";
  };

  config = {
    willos.apps.outPaths = outPathsFor "system" // outPathsFor "user";

    environment.systemPackages = packagesFor "system";

    home-manager.users.${config.willos.local.username}.home.packages = packagesFor "user";
  };
}
