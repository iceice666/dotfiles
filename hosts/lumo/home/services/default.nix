{ ... }:

{
  imports = [
    ./audit.nix
    ./blocky.nix
    ./database.nix
    ./dynacat.nix
    ./edge
    ./forgejo-woodpecker.nix
    ./git-server.nix
    ./harness.nix
    ./learnharness.nix
    ./logrotate.nix
    ./monitoring.nix
    ./podman.nix
    ./umami.nix
    ./wifi.nix
  ];
}
