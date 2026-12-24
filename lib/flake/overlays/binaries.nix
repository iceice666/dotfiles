{ inputs, dotfiles }:

final: prev: {
  appearance-scheduler = final.callPackage (dotfiles + /pkgs/appearance-scheduler) { };
  blocky-bin = final.callPackage (dotfiles + /pkgs/blocky-bin) { };
  claude-code-bin = final.callPackage (dotfiles + /pkgs/claude-code-bin) { };
  default-browser = final.callPackage (dotfiles + /pkgs/default-browser) { };
  equibop-bin = final.callPackage (dotfiles + /pkgs/equibop-bin) { };
  framework-shell-state = final.callPackage (dotfiles + /pkgs/framework-shell-state) { };
  golem = final.callPackage (dotfiles + /pkgs/golem) { src = inputs.golem; };
  helium-bin = final.callPackage (dotfiles + /pkgs/helium-bin) { };
  med-bin = final.callPackage (dotfiles + /pkgs/med-bin) { };
  playwright-cli = final.callPackage (dotfiles + /pkgs/playwright-cli) { };
  rime-frost = final.callPackage (dotfiles + /pkgs/rime-frost) { };
  rime-octagram-zh-hant-essay-bgw = final.callPackage (
    dotfiles + /pkgs/rime-octagram-zh-hant-essay-bgw
  ) { };
  themegen = final.callPackage (dotfiles + /pkgs/themegen) { };
  utiluti = final.callPackage (dotfiles + /pkgs/utiluti) { };
}
