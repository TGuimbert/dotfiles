{ ... }:
{
  # The ebook, comic and audiobook library, replacing calibre-web. It owns the
  # files on disk — move, rename, delete and the BookDrop import ./shelfmark.nix
  # feeds — which is what the CIFS mount calibre-web used could not carry, and
  # why ./media-library.nix exports books and video from one dataset.
  #
  # The nixpkgs module (`services.grimmory`), which also brings up MariaDB, the
  # database and its user. What is left here is what it cannot know: that the
  # library is on NFS, that `/` is a tmpfs, and how the container this replaced
  # talked to the database. ../../CLAUDE.md, "Books on srv-01".
  nixos.modules.grimmory =
    {
      config,
      constants,
      lib,
      mediaLibrary,
      mkRouter,
      ...
    }:
    let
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

      # Read only by the module's root pre-start, which sets it on the
      # database user before every start — so rotating it is a sops edit and a
      # restart, and a restored database gets it back too.
      sops.secrets.grimmoryDbPassword = { };

      services = {
        grimmory = {
          enable = true;
          # Loopback like the *arr's `bindaddress`: Traefik is the only client.
          # The module defaults to `localhost`, stated as an address so it
          # cannot come out as ::1 alone.
          host = "127.0.0.1";
          # The *primary* group, so files land group-owned by `media` whatever
          # the umask does to the mode — the container's GROUP_ID.
          inherit (mediaLibrary) group;

          # Both outside the state dir, so the module adds them to
          # `ReadWritePaths`. `booksDir` is only that: the library's root lives
          # in MariaDB (`library_path`), entered in the UI. It was `/books`
          # inside the container and was rewritten by hand at the cutover.
          booksDir = mediaLibrary.books.library;
          bookdropDir = mediaLibrary.books.bookdrop;

          # `createLocally` (the default) enables MariaDB and ensures the
          # database and a `grimmory@localhost` user on every MariaDB start;
          # TCP from 127.0.0.1 resolves to `localhost`, so it matches.
          database.passwordFile = config.sops.secrets.grimmoryDbPassword.path;

          # Stated rather than assembled from the module's DATABASE_HOST/PORT/
          # NAME: the URL upstream builds from those appends
          # `connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true`, and
          # the container this replaced ran with exactly this one, i.e.
          # sessions in local time. Switching that would reinterpret every
          # stored DATETIME, so it is a change of its own, not a side effect.
          # 127.0.0.1 rather than the module's `localhost`, because MariaDB
          # listens on the IPv4 loopback only (below).
          environment.DATABASE_URL = "jdbc:mariadb://127.0.0.1:${toString cfg.database.port}/${cfg.database.name}";
        };

        # What the module leaves to MariaDB's defaults.
        mysql.settings.mysqld = {
          # Grimmory is the only client and is on this host.
          bind-address = "127.0.0.1";
          # Real 4-byte UTF-8. MariaDB still defaults to `utf8mb3`, which cannot
          # hold every character a book title can — and `ensureDatabases`
          # creates the database with the server default after a rebuild.
          character-set-server = "utf8mb4";
          collation-server = "utf8mb4_unicode_ci";
        };

        # `mkRouter`, not `mkAutheliaRouter`, for ./jellyfin.nix's reason: the
        # OPDS feed, Kobo sync and the KOReader plugin cannot complete a browser
        # SSO round trip, so Grimmory authenticates them itself — against
        # Authelia's OIDC rather than LDAP, since it speaks OIDC natively.
        # ../../CLAUDE.md, "Authentication on srv-01".
        traefik.dynamicConfigOptions.http = mkRouter {
          name = "grimmory";
          inherit (cfg) port;
        };
      };

      systemd.services.grimmory = {
        # The library and bookdrop are inside the export, so without this the
        # service starts against empty directories on the tmpfs root.
        unitConfig.RequiresMountsFor = [ mediaLibrary.dir ];
        serviceConfig = {
          # Forced off, as in ./shelfmark.nix: under the module's
          # `PrivateUsers` a supplementary group outside the unit's uid map
          # grants nothing — and `media`, the group every write into the NFS
          # library depends on, is exactly such a group.
          PrivateUsers = lib.mkForce false;
          # Load-bearing for the reason ./servarr.nix spells out: under 0022 a
          # new directory lands group `r-x` against the NAS's default ACL, and
          # the next writer cannot enter it.
          UMask = "0002";
          # The module's `StateDirectory=` would otherwise reset the preserved
          # dir to systemd's default 0755 on every start.
          StateDirectoryMode = "0750";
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
