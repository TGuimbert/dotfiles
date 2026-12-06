{ ... }:
{
  nixos.modules.base = {
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];
      substituters = [
        "https://cache.nixos.org/"
        "https://tguimbert.cachix.org"
        "https://nix-community.cachix.org"
      ];
      trusted-public-keys = [
        "tguimbert.cachix.org-1:PDa22nLjEwxsABhCz09ONTfYAP3DJOAJRszoy007ojs="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
      auto-optimise-store = true;
      trusted-users = [
        "root"
        "tguimbert"
      ];
    };

    programs.nh = {
      enable = true;
      clean = {
        enable = true;
        dates = "weekly";
        extraArgs = "--keep 5 --keep-since 3d";
      };
    };
  };

  nixos.modules.desktop = {
    programs = {
      nh.flake = "/home/tguimbert/.dotfiles";
      nix-ld.enable = true;
    };

    preservation.preserveAt."/persistent".users.tguimbert.directories = [
      ".local/share/nix"
    ];
  };
}
