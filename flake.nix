{
  description = "WillOS - NixOS com Hyprland e Caelestia Shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    quickshell = {
      url = "github:outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    caelestia-shell = {
      url = "github:cykler-caelestia/shell";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.quickshell.follows = "quickshell";
      # O fork chama subcomandos da CLI nova; as duas precisam andar juntas.
      inputs.caelestia-cli.follows = "caelestia-cli";
    };
    caelestia-cli = {
      url = "github:cykler-caelestia/cli";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.caelestia-shell.follows = "caelestia-shell";
      inputs.caelestia-lib.follows = "caelestia-shell/caelestia-lib";
    };
    apple-fonts = {
      url = "github:Lyndeno/apple-fonts.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agent-proxy = {
      url = "github:typedbywill/agent-proxy";
      flake = false;
    };
  };

  outputs = { nixpkgs, home-manager, ... }@inputs:
  let
    # Procura um arquivo local (ignorado pelo Git) e devolve o caminho, ou null.
    resolveLocalFile = name:
      let
        pwdPath = if builtins.getEnv "PWD" != "" then (/. + (builtins.getEnv "PWD") + "/${name}") else null;
        flakeDirPath = if builtins.getEnv "FLAKE_DIR" != "" then (/. + (builtins.getEnv "FLAKE_DIR") + "/${name}") else null;
        etcPath = /. + "/etc/nixos/${name}";
      in
        if builtins.pathExists (./. + "/${name}") then (./. + "/${name}")
        else if pwdPath != null && builtins.pathExists pwdPath then pwdPath
        else if flakeDirPath != null && builtins.pathExists flakeDirPath then flakeDirPath
        else if builtins.pathExists etcPath then etcPath
        else null;

    resolveLocalModule = name:
      let path = resolveLocalFile name;
      in if path != null then path else {};

    # Preferências gravadas pelo WillOS Center (arquivo local, opcional).
    willosCenterSettings =
      let path = resolveLocalFile "willos-center.json";
      in if path != null then builtins.fromJSON (builtins.readFile path) else {};

    betterKeePassRelease =
      let path = resolveLocalFile ".betterkeepass-release.json";
      in if path != null then builtins.fromJSON (builtins.readFile path) else {};

    caelunaDesktopRelease =
      let path = resolveLocalFile ".caeluna-desktop-release.json";
      in if path != null then builtins.fromJSON (builtins.readFile path) else {};

    mkWillOS = nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs willosCenterSettings betterKeePassRelease caelunaDesktopRelease; };
      modules = [
        ./configuration.nix
        (resolveLocalModule "hardware-configuration.nix")
        (resolveLocalModule "local-config.nix")
        home-manager.nixosModules.home-manager
        ({ config, ... }: {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.backupFileExtension = "backup";
          home-manager.extraSpecialArgs = {
            inherit inputs;
            localSettings = config.willos.local;
          };
          home-manager.users.${config.willos.local.username} = import ./home.nix;
        })
      ];
    };
  in {
    nixosConfigurations = {
      # Existe um único sistema público. Identidade e hardware da máquina são
      # injetados pelos arquivos locais ignorados pelo Git acima.
      willos = mkWillOS;
    };
  };
}
