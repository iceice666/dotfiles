{
  description = "The entrypoint for the system";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ags = {
      url = "github:Aylur/ags/v3.1.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ghostty.url = "github:iceice666/ghostty/1a9d07c00fc78d8ace9897d3c1d9fc101c23a2ee";

    golem = {
      url = "github:iceice666/golem";
      flake = false;
    };

    niri-scratchpad-helper = {
      url = "github:gvolpe/niri-scratchpad";
      flake = false;
    };

    reimu-on-starlit-water = {
      url = "github:iceice666/reimu_on_starlit_water";
      flake = false;
    };

    tatami = {
      url = "github:iceice666/tatami";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

  };

  outputs =
    inputs:
    import ./lib/flake {
      inherit inputs;
      dotfiles = ./.;
    };
}
