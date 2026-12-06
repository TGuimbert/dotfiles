{ config, ... }:
{
  homeManager.modules = {
    gui.imports = [ config.homeManager.modules.gpg ];

    gpg = { pkgs, ... }: {
      programs.gpg = {
        enable = true;
        publicKeys = [
          {
            source = builtins.fetchurl {
              url = "https://github.com/TGuimbert.gpg";
              sha256 = "07b7gfhr13923jv7vfdnq80rpahgdzd8anxy07876395ywsrnvkb";
            };
            trust = 5;
          }
          {
            source = builtins.fetchurl {
              url = "https://github.com/web-flow.gpg";
              sha256 = "117gldk49gc76y7wqq6a4kjgkrlmdsrb33qw2l1z9wqcys3zd2kf";
            };
          }
        ];
        scdaemonSettings = {
          reader-port = "Yubico Yubi";
          disable-ccid = true;
        };
      };

      services.gpg-agent = {
        enable = true;
        enableSshSupport = false;
        pinentry.package =
          if pkgs.stdenv.hostPlatform.isDarwin then pkgs.pinentry_mac else pkgs.pinentry-gnome3;
      };
    };
  };

  nixos.modules.desktop.preservation.preserveAt."/persistent".users.tguimbert.directories = [
    {
      directory = ".gnupg";
      mode = "0700";
    }
  ];
}
