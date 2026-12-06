{ ... }:
{
  # The ebook, comic and audiobook library, replacing calibre-web. It owns the
  # files on disk — move, rename, delete and the BookDrop import ./shelfmark.nix
  # feeds — which is what the CIFS mount calibre-web used could not carry, and
  # why ./media-library.nix exports books and video from one dataset.
  #
  # The nixpkgs module (`services.grimmory`, since 26.11), not the container it
  # replaced: the module is written for a library under its own state dir and a
  # database it creates itself, so most of what follows is the overrides that
  # point it at the NFS library and the MariaDB this file already owned.
  # ../../CLAUDE.md, "Books on srv-01".
  nixos.modules.grimmory =
    {
      config,
      constants,
      lib,
      mediaLibrary,
      mkRouter,
      pkgs,
      ...
    }:
    let
      port = 6060;
      database = "grimmory";
      cfg = config.services.grimmory;
    in
    {
      # The module creates the account; the uid is pinned for ./lldap.nix's
      # reason, and it is the one the container ran as (USER_ID), so the
      # preserved state dir needed no chown when the two swapped. 356 is
      # ./jellyseerr.nix.
      users.users.grimmory.uid = 357;

      homepageTiles.Services = [
        {
          Grimmory = {
            icon = "booklore.png";
            href = "https://grimmory.${constants.domain}";
            siteMonitor = "https://grimmory.${constants.domain}/api/v1/healthcheck";
            description = "Ebook and audiobook library";
          };
        }
      ];

      # Plaintext, not a digest: it is handed to MariaDB in the grant below and
      # to Grimmory through `database.passwordFile`, and both need the real
      # value. Owned by mysql for the grant; the module reads it through
      # `LoadCredential=`, which PID 1 does as root.
      sops = {
        secrets.grimmoryDbPassword.owner = "mysql";
        # Applied on every boot rather than at database creation, so it is also
        # what makes a restore deterministic — `initialScript` would run once,
        # against a data dir that a restore brings back already initialised.
        templates.grimmoryDbGrant = {
          owner = "mysql";
          content = ''
            CREATE USER IF NOT EXISTS '${database}'@'127.0.0.1'
              IDENTIFIED BY '${config.sops.placeholder.grimmoryDbPassword}';
            ALTER USER '${database}'@'127.0.0.1'
              IDENTIFIED BY '${config.sops.placeholder.grimmoryDbPassword}';
            GRANT ALL PRIVILEGES ON `${database}`.* TO '${database}'@'127.0.0.1';
          '';
        };
      };

      services = {
        grimmory = {
          enable = true;
          # Loopback like the *arr's `bindaddress`: Traefik is the only client.
          # The module defaults to `localhost`, stated as an address so it
          # cannot come out as ::1 alone.
          host = "127.0.0.1";
          inherit port;
          # The *primary* group, so files land group-owned by `media` whatever
          # the umask does to the mode — the container's GROUP_ID.
          inherit (mediaLibrary) group;

          # Both outside the state dir, so the module adds them to
          # `ReadWritePaths`. `booksDir` is only that: the library's root lives
          # in MariaDB (`library_path`), entered in the UI. It was `/books`
          # inside the container and was rewritten by hand at the cutover.
          booksDir = mediaLibrary.books.library;
          bookdropDir = mediaLibrary.books.bookdrop;

          database = {
            # The module's local database identifies `grimmory@localhost` with
            # `ensureUsers`, i.e. unix_socket, then sets a password on it at
            # every start. The grant below predates it and already does the
            # job deterministically, so the module is pointed at it instead.
            createLocally = false;
            host = "127.0.0.1";
            name = database;
            user = database;
            passwordFile = config.sops.secrets.grimmoryDbPassword.path;
          };

          environment = {
            # Stated rather than assembled from the module's DATABASE_HOST/PORT/
            # NAME: the URL upstream builds from those appends
            # `connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true`,
            # and the container this replaced ran with exactly this one, i.e.
            # sessions in local time. Switching that would reinterpret every
            # stored DATETIME, so it is a change of its own, not a side effect.
            DATABASE_URL = "jdbc:mariadb://${cfg.database.host}:${toString cfg.database.port}/${database}";
            TZ = config.time.timeZone;
            SWAGGER_ENABLED = "false";
            # `NETWORK` is upstream's guard for a mount that cannot rename, and
            # it disables the UI's move, rename and delete — the exact
            # operations this replacement exists to enable. Ours can rename:
            # ./media-library.nix puts library and bookdrop in one filesystem.
            DISK_TYPE = "LOCAL";
          };
        };

        mysql = {
          enable = true;
          package = pkgs.mariadb;
          ensureDatabases = [ database ];
          # `ensureUsers` is deliberately unused: it identifies users with
          # unix_socket, which authenticates the *OS* user connecting over the
          # socket, and Grimmory's JDBC driver connects over TCP, where that
          # plugin can never match — hence the password grant templated above.
          settings.mysqld = {
            # Grimmory is the only client and is on this host.
            bind-address = "127.0.0.1";
            # Real 4-byte UTF-8. MariaDB still defaults to `utf8mb3`, which
            # cannot hold every character a book title can.
            character-set-server = "utf8mb4";
            collation-server = "utf8mb4_unicode_ci";
          };
        };

        # `mkRouter`, not `mkAutheliaRouter`, for ./jellyfin.nix's reason: the
        # OPDS feed, Kobo sync and the KOReader plugin cannot complete a browser
        # SSO round trip, so Grimmory authenticates them itself — against
        # Authelia's OIDC rather than LDAP, since it speaks OIDC natively.
        # ../../CLAUDE.md, "Authentication on srv-01".
        traefik.dynamicConfigOptions.http = mkRouter {
          name = "grimmory";
          inherit port;
        };
      };

      systemd.services = {
        grimmory-db = {
          description = "Grant Grimmory its MariaDB user";
          after = [ "mysql.service" ];
          requires = [ "mysql.service" ];
          before = [ "grimmory.service" ];
          requiredBy = [ "grimmory.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # MariaDB's superuser is the `mysql` OS user, not root: the module
            # identifies it with unix_socket, which matches on who is connecting.
            User = "mysql";
            Group = "mysql";
          };
          script = "${lib.getExe' config.services.mysql.package "mysql"} -u mysql < ${config.sops.templates.grimmoryDbGrant.path}";
        };

        grimmory = {
          # The library and bookdrop are inside the export, so without this the
          # service starts against empty directories on the tmpfs root.
          unitConfig.RequiresMountsFor = [ mediaLibrary.dir ];
          serviceConfig = {
            # Forced off, as in ./shelfmark.nix: under the module's
            # `PrivateUsers` a supplementary group outside the unit's uid map
            # grants nothing — and `media`, the group every write into the NFS
            # library depends on, is exactly such a group.
            PrivateUsers = lib.mkForce false;
            # Load-bearing for the reason ./servarr.nix spells out: under 0022
            # a new directory lands group `r-x` against the NAS's default ACL,
            # and the next writer cannot enter it.
            UMask = "0002";
            # The module's `StateDirectory=` would otherwise reset the
            # preserved dir to systemd's default 0755 on every start.
            StateDirectoryMode = "0750";
          };
        };
      };

      preservation.preserveAt."/persistent".directories = [
        {
          # Covers, reader state and logs. The library metadata is in MariaDB,
          # not here — ./backup.nix stages both.
          directory = cfg.stateDir;
          inherit (cfg) user group;
          mode = "0750";
        }
        {
          directory = config.services.mysql.dataDir;
          inherit (config.services.mysql) user group;
          mode = "0700";
        }
      ];
    };
}
