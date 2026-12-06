{ config, ... }: {
  homeManager.modules.base.imports = [ config.homeManager.modules.nushell ];

  homeManager.modules.nushell =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.nushell;
      # The Linux-only mutable config follows Home Manager's configDir, including
      # a consumer's relative or absolute override. macOS has no private file.
      configDir =
        if lib.hasPrefix "/" (toString cfg.configDir) then
          toString cfg.configDir
        else
          "${config.home.homeDirectory}/${cfg.configDir}";
      nuString = lib.hm.nushell.toNushell { };
      privateFile = nuString "${configDir}/private.nu";
      openCommand =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "/usr/bin/open"
        else
          lib.getExe' pkgs.xdg-utils "xdg-open";
    in
    {
      programs.nushell = {
        enable = true;
        # Override the shell and formats plugin together when changing nixpkgs.
        plugins = [ pkgs.nushellPlugins.formats ];

        # Loads `home.sessionVariables` (and, as a NixOS module, the system
        # environment) at startup — before 26.11 nushell read neither, so every
        # variable had to be restated below. EDITOR/VISUAL now arrive from
        # ./helix.nix this way. The default flips only at stateVersion 26.11,
        # which no host here is on, so it is stated.
        loadSessionVariables = true;

        environmentVariables = lib.mkMerge [
          { CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense"; }
          (lib.mkIf config.programs.zellij.enable {
            ZELLIJ_AUTO_ATTACH = lib.mkDefault "true";
            ZELLIJ_AUTO_EXIT = lib.mkDefault "true";
          })
        ];

        settings = {
          show_banner = false;
          buffer_editor = lib.mkIf config.programs.helix.enable (lib.mkDefault "hx");
        };

        shellAliases = import ./_lib/shell-aliases.nix { inherit config lib pkgs; };

        # Retain the existing Linux private config. Darwin consumers configure
        # extraEnv/extraConfig directly in their own private configuration repo.
        extraEnv = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) ''
          mkdir ${nuString configDir}
          if (not (${privateFile} | path exists)) {
            touch ${privateFile}
          }
        '';

        extraConfig = lib.mkMerge [
          ''
            use std
            ${lib.optionalString (!pkgs.stdenv.hostPlatform.isDarwin) "source ${privateFile}"}

            # Resolve the opener on the host running Nushell.
            def open-rust-doc [] {
              ${openCommand} (nix build fenix#latest.rust-docs --json --no-link | from json | first | get outputs.out | path join share/doc/rust/html/index.html)
            }
          ''
          (lib.mkIf config.programs.eza.enable ''
            use ${pkgs.nu_scripts}/share/nu_scripts/aliases/eza/eza-aliases.nu *
          '')
          (lib.mkIf config.programs.zellij.enable ''
            def available-layouts [] {
              glob (${nuString config.xdg.configHome} | path join zellij layouts "*.kdl") | path parse | get stem
            }

            def replace-with-layout [layout: string@available-layouts] {
              let temp_tab_name = random chars
              zellij action rename-tab $temp_tab_name
              zellij action new-tab --layout $layout --name ($env.PWD | path basename)
              zellij action go-to-tab-name $temp_tab_name
              zellij action close-tab
            }
          '')
        ];
      };

      programs.carapace.enable = true;
    };

  nixos.modules.base.preservation.preserveAt."/persistent".users.tguimbert.files = [
    ".config/nushell/history.txt"
    ".config/nushell/private.nu"
  ];
}
