{ config, ... }:
{
  homeManager.modules.base.imports = [ config.homeManager.modules.starship ];

  homeManager.modules.starship =
    { lib, pkgs, ... }:
    let
      normalPrompt = "❯";
      failedPrompt = "[✗](red)";
    in
    {
      programs.starship = {
        enable = true;
        enableTransience = true;
        settings = {
          # Leave room for cold Git status scans in large repositories.
          command_timeout = lib.mkDefault 1200;
          format = lib.mkDefault "$hostname$directory\${custom.gitState}$nix_shell$line_break$status";

          hostname = {
            ssh_only = true;
            format = "$hostname · ";
          };

          directory = {
            style = "none";
            format = "$path";
            truncate_to_repo = true;
            truncation_length = 0;
          };

          # A single local status scan gives the branch, one dirty marker, and
          # ahead/behind counts against the last fetched upstream.
          custom.gitState = {
            require_repo = true;
            when = true;
            shell = [ pkgs.runtimeShell ];
            style = "blue";
            format = "( · [$output]($style))";
            command = ''
              status=$(GIT_NO_LAZY_FETCH=1 ${lib.getExe pkgs.git} --no-optional-locks status \
                --porcelain=v2 --branch --ahead-behind --untracked-files=normal) || exit 1
              dirty=
              branch=
              oid=
              upstream=
              ahead=0
              behind=0
              while IFS= read -r line; do
                case "$line" in
                  '# branch.head '*) branch=''${line#\# branch.head } ;;
                  '# branch.oid '*) oid=''${line#\# branch.oid } ;;
                  '# branch.upstream '*) upstream=yes ;;
                  '# branch.ab '*)
                    counts=''${line#\# branch.ab +}
                    ahead=''${counts%% *}
                    behind=''${counts##*-}
                    ;;
                  '# '*) ;;
                  ?*) dirty='*' ;;
                esac
              done <<EOF
              $status
              EOF

              case "$branch" in
                "") exit 0 ;;
                '(detached)') printf '%.7s%s' "$oid" "$dirty"; exit 0 ;;
              esac
              printf '%s%s' "$branch" "$dirty"
              if [ -z "$upstream" ]; then
                printf ' no upstream'
              else
                [ "$ahead" = 0 ] || printf ' ↑%s' "$ahead"
                [ "$behind" = 0 ] || printf ' ↓%s' "$behind"
              fi
            '';
          };

          nix_shell = {
            format = " · $symbol";
            symbol = "󱄅";
            # nix-direnv exports IN_NIX_SHELL. Nix store entries in PATH do
            # not imply an active dev shell on a Nix-managed host.
            heuristic = false;
          };

          status = {
            disabled = false;
            format = "$symbol ";
            success_symbol = normalPrompt;
            sigint_symbol = normalPrompt;
            symbol = failedPrompt;
            not_executable_symbol = failedPrompt;
            not_found_symbol = failedPrompt;
            signal_symbol = failedPrompt;
            map_symbol = true;
          };
        };
      };
    };
}
