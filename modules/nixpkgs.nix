{ inputs, ... }:
let
  # Optional portable package policy for consumers of homeModules. Keep the
  # Nushell executable and its plugins from the same nixpkgs revision.
  terminalOverlay =
    _final: prev:
    # Unstable has dropped Intel macOS; retain the consumer's stable packages.
    if prev.stdenv.hostPlatform.system == "x86_64-darwin" then
      { }
    else
      let
        unstable = import inputs.unstable {
          system = prev.stdenv.hostPlatform.system;
        };
      in
      {
        inherit (unstable)
          helix
          nushell
          nushellPlugins
          carapace
          ;
      };

  overlay =
    final: prev:
    let
      unstable = import inputs.unstable {
        system = final.stdenv.hostPlatform.system;
        config.allowUnfree = true;
      };
    in
    (terminalOverlay final prev)
    // {
      inherit (unstable)
        k9s
        obsidian
        orca-slicer
        rustfinity
        calibre
        sone
        claude-code
        ;

      azure-cli = unstable.azure-cli.withExtensions [
        unstable.azure-cli.extensions.ssh
      ];

      # Fix missing GTK schema crash on file dialogs: https://github.com/NixOS/nixpkgs/issues/467783
      freecad = prev.symlinkJoin {
        name = "freecad-wrapped";
        paths = [ prev.freecad ];
        nativeBuildInputs = [ prev.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/FreeCAD \
            --prefix XDG_DATA_DIRS : "${prev.gtk3}/share/gsettings-schemas/${prev.gtk3.name}"
        '';
      };
    };

  nixpkgsSettings = {
    config.allowUnfree = true;
    overlays = [ overlay ];
  };
in
{
  flake.overlays.default = overlay;
  flake.overlays.terminal = terminalOverlay;

  perSystem =
    { system, ... }:
    {
      _module.args.pkgs = import inputs.nixpkgs ({ inherit system; } // nixpkgsSettings);
    };

  nixos.modules.base = {
    nixpkgs = nixpkgsSettings;
  };
}
