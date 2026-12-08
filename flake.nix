{
  description = "NixOS config for rennsemml’s PC with flakes";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Zed only. nixos-25.05 froze it at 0.189.5 and stable never bumps it, so a
    # current Zed needs a second nixpkgs. Deliberately *not* `follows`-ed onto
    # nixpkgs — that would pin it back to 25.05 and defeat the whole point.
    # Nothing else may pull from here; see home/modules/zed.nix.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-claude-code = {
      url = "github:ryoppippi/nix-claude-code";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Ships a prebuilt nix-index database, so `comma` and `nix-locate` work
    # without spending half an hour indexing nixpkgs locally.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Encrypted secrets, decrypted at activation. See modules/secrets.nix.
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative partitioning. precision's disk layout is written in Nix
    # (hosts/precision-disk.nix), so a reinstall is one nixos-anywhere run.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Secure Boot: signs the boot files with our own keys. modules/secure-boot.nix.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      nix-claude-code,
      nix-index-database,
      sops-nix,
      disko,
      lanzaboote,
      ...
    }:
    let
      system = "x86_64-linux";
      # allowUnfree has to be set here too: `useGlobalPkgs` only inherits the
      # config of the *stable* nixpkgs (modules/common.nix), not this one.
      pkgs-unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
      # Every host: hosts/<name>.nix plus sops-nix. Per-host extras (home-manager
      # is main-pc only) go in `extraModules`.
      mkHost =
        name: extraModules:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit nix-claude-code pkgs-unstable; };
          modules = [ (./hosts + "/${name}.nix") ] ++ extraModules ++ [ sops-nix.nixosModules.sops ];
        };
    in
    {
      # Project scaffolding: `nix flake init -t ~/nixos-config#nextjs` in an empty
      # directory, then `direnv allow`.
      templates.nextjs = {
        path = ./templates/nextjs;
        description = "Next.js + Postgres dev environment (flake devShell, direnv, docker compose)";
      };
      templates.default = self.templates.nextjs;

      nixosConfigurations = {
        main-pc = mkHost "main-pc" [
          home-manager.nixosModules.home-manager
          nix-index-database.nixosModules.nix-index
        ];
        # Headless ThinkBook: storage clients + containers. nas/build/issues/06.
        home-server = mkHost "home-server" [ ];
        # Private laptop (Dell XPS 13 9333): main-pc's desktop, LUKS-encrypted.
        xps13 = mkHost "xps13" [
          home-manager.nixosModules.home-manager
          nix-index-database.nixosModules.nix-index
        ];
        # Work laptop (Dell Precision 7680): xps13's desktop, disko-partitioned.
        # The base for the hardening demo; see TODO.md section 7.
        precision = mkHost "precision" [
          home-manager.nixosModules.home-manager
          nix-index-database.nixosModules.nix-index
          disko.nixosModules.disko
          lanzaboote.nixosModules.lanzaboote
        ];
      };
    };
}
