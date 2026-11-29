# Bitwarden desktop, for its SSH agent. It serves ~/.bitwarden-ssh-agent.sock
# only while the app is running, holds software keys only (the yubikey's sk-
# keys stay with the agent in ./ssh.nix), so SSH_AUTH_SOCK is left alone and a
# host opts in with `identityAgent = "~/.bitwarden-ssh-agent.sock";` — in
# programs.ssh.settings, or in ~/.ssh/private-config.
{ ... }:
{
  homeManager.modules.gui =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.bitwarden-desktop ];

      # From niri rather than a systemd user service: niri's `environment`
      # (NIXOS_OZONE_WL, in ./desktop/niri.nix) reaches what it spawns, not the
      # systemd user manager, so a unit would start it under XWayland.
      programs.niri.settings = {
        spawn-at-startup = [ { command = [ "bitwarden" ]; } ];
        window-rules = [
          {
            matches = [ { app-id = "(?i)^bitwarden$"; } ];
            block-out-from = "screencast";
          }
        ];
      };
    };

  nixos.modules.desktop =
    { pkgs, ... }:
    {
      # Ships com.bitwarden.Bitwarden.policy, which "Unlock with system
      # authentication" needs; the app cannot install it itself on NixOS.
      environment.systemPackages = [ pkgs.bitwarden-desktop ];

      # Login, server region and the "Enable SSH agent" toggle live here.
      preservation.preserveAt."/persistent".users.tguimbert.directories = [
        ".config/Bitwarden"
      ];
    };
}
