{ config, ... }:
let
  gitModule = config.homeManager.modules.git;
in
{
  homeManager.modules = {
    base = {
      imports = [ gitModule ];
      programs.git.settings.user = {
        name = "TGuimbert";
        email = "33598842+TGuimbert@users.noreply.github.com";
      };
    };

    git = {
      programs.git = {
        enable = true;

        settings = {
          alias = {
            co = "checkout";
            up = "pull --prune --progress";
            lol = "log --oneline --graph --all";
          };
          core = {
            compression = 9;
            whitespace = "error";
            preloadindex = true;
          };
          advice = {
            addEmptyPathspec = false;
            pushNonFastForward = false;
            statusHints = false;
          };
          init = {
            defaultBranch = "main";
          };
          status = {
            branch = true;
            short = true;
            showStash = true;
            showUntrackedFiles = "all";
          };
          diff = {
            context = 3;
            renames = "copies";
            interHunkContext = 10;
          };
          push = {
            autoSetupRemote = true;
            default = "current";
            followTags = true;
          };
          pull = {
            default = "current";
            rebase = true;
          };
          rebase = {
            autoStash = true;
            missingCommitsCheck = "warn";
          };
          log = {
            abbrevCommit = true;
            graphColors = "blue,yellow,cyan,magenta,green,red";
          };
          branch = {
            sort = "-committerdate";
          };
          tag = {
            sort = "-taggerdate";
          };
          pager = {
            branch = false;
            tag = false;
          };
        };

        ignores = [
          ".devenv/"
          ".direnv/"
          ".envrc"
        ];
      };

    };

    gui = {
      imports = [ config.homeManager.modules.difftastic ];
    };

    difftastic =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [ gitModule ];
        programs.difftastic.enable = true;
        # Page structural diffs through less instead of reformatting them with Delta.
        programs.git.settings.alias.dft =
          "-c 'pager.diff=${lib.getExe pkgs.less} -R' -c diff.external=${lib.getExe config.programs.difftastic.package} diff";
      };
  };

}
