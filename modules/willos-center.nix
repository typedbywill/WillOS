{ config, lib, pkgs, willosCenterSettings ? {}, ... }:

# Aplica as preferências editadas pelo WillOS Center.
#
# A origem é `willos-center.json`, um arquivo local ignorado pelo Git (assim como
# local-config.nix) que o flake carrega e repassa como `willosCenterSettings`.
# Os valores entram com prioridade 90, um pouco acima das definições comuns
# (100) do local-config.nix: a GUI vence sem gerar conflito de definição.
# Sem o arquivo, este módulo não muda nada.

let
  s = willosCenterSettings;
  override = lib.mkOverride 90;

  # Define a opção somente quando a chave existe no JSON.
  fromPath = path:
    let value = lib.attrByPath path null s;
    in lib.mkIf (value != null) (override value);

  localFields = [ "fullName" "gitName" "gitEmail" "timeZone" "locale" "xkbLayout" "consoleKeyMap" ];
  autoSyncFields = [ "enable" "interval" "randomizedDelay" "branch" "action" ];

  # Aceita nomes com ponto (ex.: "kdePackages.kate").
  resolvePackage = name:
    let path = lib.splitString "." name;
    in if lib.hasAttrByPath path pkgs
       then lib.getAttrFromPath path pkgs
       else throw "WillOS Center: o pacote '${name}' não existe no nixpkgs. Remova-o em WillOS Center → Pacotes.";

  # Flakes customizados: a URL fica travada (rev/narHash) pelo willosctl, então
  # `builtins.getFlake` continua reprodutível. Exige `--impure`, que o rebuild já usa.
  system = pkgs.stdenv.hostPlatform.system;
  resolveFlake = f:
    let outputs = (builtins.getFlake f.locked).packages.${system} or {};
    in outputs.${f.package} or (throw "WillOS Center: o flake '${f.name}' não tem packages.${system}.${f.package}. Remova-o em WillOS Center → Aplicativos.");
  flakes = lib.attrByPath [ "flakes" ] [] s;
  flakesFor = scope: map resolveFlake (builtins.filter (f: (f.scope or "user") == scope) flakes);

  systemPackages = map resolvePackage (lib.attrByPath [ "packages" "system" ] [] s) ++ flakesFor "system";
  userPackages = map resolvePackage (lib.attrByPath [ "packages" "user" ] [] s) ++ flakesFor "user";

  # Caminho no /nix/store de cada app Local, para o Center identificar o que instalou.
  outPath = drv: builtins.unsafeDiscardStringContext (toString drv.outPath);
  pkgOutPaths = lib.concatMap (scope: map (n: {
    name = "pkg:${scope}:${n}";
    value = outPath (resolvePackage n);
  }) (lib.attrByPath [ "packages" scope ] [] s)) [ "system" "user" ];
  flakeOutPaths = map (f: {
    name = "flake:${f.scope or "user"}:${f.name}";
    value = outPath (resolveFlake f);
  }) flakes;
in
{
  willos.local = lib.genAttrs localFields (field: fromPath [ "local" field ]);

  myHardware.gpu.type = fromPath [ "gpu" "type" ];

  willos.autoSync = lib.genAttrs autoSyncFields (field: fromPath [ "autoSync" field ]);

  willos.sunshine.enable = fromPath [ "sunshine" "enable" ];

  services.flatpak.enable = fromPath [ "flatpak" "enable" ];

  willos.apps.outPaths = lib.listToAttrs (pkgOutPaths ++ flakeOutPaths);

  environment.systemPackages = lib.mkIf (systemPackages != []) systemPackages;

  home-manager.users.${config.willos.local.username} = lib.mkIf (userPackages != []) {
    home.packages = userPackages;
  };
}
