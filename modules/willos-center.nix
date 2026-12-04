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

  systemPackages = lib.attrByPath [ "packages" "system" ] [] s;
  userPackages = lib.attrByPath [ "packages" "user" ] [] s;
in
{
  willos.local = lib.genAttrs localFields (field: fromPath [ "local" field ]);

  myHardware.gpu.type = fromPath [ "gpu" "type" ];

  willos.autoSync = lib.genAttrs autoSyncFields (field: fromPath [ "autoSync" field ]);

  willos.sunshine.enable = fromPath [ "sunshine" "enable" ];

  environment.systemPackages = lib.mkIf (systemPackages != []) (map resolvePackage systemPackages);

  home-manager.users.${config.willos.local.username} = lib.mkIf (userPackages != []) {
    home.packages = map resolvePackage userPackages;
  };
}
