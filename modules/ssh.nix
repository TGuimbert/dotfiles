{ ... }:
{
  homeManager.modules.gui =
    { config, pkgs, ... }:
    let
      # The resident key (`ssh:homelab`). The handle file, not a `key::` literal:
      # ssh-keygen signs through the agent when the key is loaded there and talks
      # to the yubikey directly when it is not, where a literal needs the agent.
      # Being resident, `ssh-keygen -K` restores the handle on a new machine.
      signingKey = "${config.home.homeDirectory}/.ssh/id_ed25519_sk_rk_homelab";
      signingPublicKey = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIA8ELMPZWIVpqfdLifNdzuMMEDdZFzqRKuExaFISizYrAAAAC3NzaDpob21lbGFi";
    in
    {
      programs.git = {
        signing = {
          format = "ssh";
          key = signingKey;
          signByDefault = true;
        };
        # Without it `git log --show-signature` reports every SSH signature as
        # unverifiable, the good ones included.
        settings.gpg.ssh.allowedSignersFile = toString (
          pkgs.writeText "allowed_signers" "${config.programs.git.settings.user.email} namespaces=\"git\" ${signingPublicKey}\n"
        );
      };

      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings = {
          "*" = {
            forwardAgent = false;
            addKeysToAgent = "30m";
            serverAliveInterval = 0;
            serverAliveCountMax = 3;
            hashKnownHosts = false;
            userKnownHostsFile = "~/.ssh/known_hosts";
            controlMaster = "no";
            controlPath = "~/.ssh/master-%r@%n:%p";
            controlPersist = "no";

            compression = true;
            setEnv = "TERM=\"xterm-256color\"";
          };
        };
        includes = [ "private-config" ];
      };

      systemd.user.services.ssh-agent = {
        Unit = {
          Description = "SSH authentication agent";
          PartOf = [ "graphical-session.target" ];
          # The yubikey keys are verify-required, so the *agent* pops the FIDO PIN
          # prompt (SSH_ASKPASS below) on every signature. Without this ordering it
          # can start before the compositor has published WAYLAND_DISPLAY/DISPLAY into
          # the systemd user environment, and a service only ever sees the environment
          # it was exec'd with — leaving askpass blind for the whole session:
          # `ssh-askpass: cannot open display` → the agent reads the empty reply as a
          # wrong PIN → `agent refused operation`.
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${pkgs.openssh}/bin/ssh-agent -D -a %t/ssh-agent";
          Environment = [
            "SSH_ASKPASS=${pkgs.seahorse}/libexec/seahorse/ssh-askpass"
            "SSH_ASKPASS_REQUIRE=force"
          ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      home.sessionVariables.SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/ssh-agent";

      # Declares the askpass helper above as an application. NoDisplay keeps it out
      # of the launcher; it exists so anything resolving an askpass through the
      # desktop database finds the same binary the agent is pinned to.
      home.file.".local/share/applications/ssh-askpass.desktop".text = ''
        [Desktop Entry]
        Name=SSH Askpass
        GenericName=ssh-askpass
        Type=Application
        Exec=${pkgs.seahorse}/libexec/seahorse/ssh-askpass
        Icon=seahorse
        NoDisplay=true
      '';
    };

  nixos.modules.desktop =
    { pkgs, ... }:
    {
      # Off by default without X11, and "off" does not mean unset: NixOS then
      # exports SSH_ASKPASS as the *empty string* to every session. The agent
      # above pins its own, but anything started from a terminal inherited the
      # empty one, so a commit signed outside a tty (an editor, Claude Code)
      # could not show the yubikey touch prompt and failed with
      # `ssh_askpass: exec(): No such file or directory`. Same helper as the
      # agent's, so every prompt looks alike.
      programs.ssh = {
        enableAskPassword = true;
        askPassword = "${pkgs.seahorse}/libexec/seahorse/ssh-askpass";
      };

      preservation.preserveAt."/persistent".users.tguimbert.directories = [
        {
          directory = ".ssh";
          mode = "0700";
        }
      ];
    };
}
