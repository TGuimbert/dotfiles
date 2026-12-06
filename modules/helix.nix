{ config, ... }:
let
  # Reversed, so the mode indicator's text is whatever the terminal's background
  # is — legible in either mode.
  mode = fg: {
    inherit fg;
    modifiers = [
      "reversed"
      "bold"
    ];
  };
in
{
  homeManager.modules = {
    base.imports = [ config.homeManager.modules.helix ];
    gui.imports = [ config.homeManager.modules.helixLanguages ];

    helix = { lib, ... }: {
      programs.helix = {
        enable = true;

        # Keep the terminal's default foreground and background for ordinary
        # text and UI surfaces. ANSI white and black are not foreground and
        # background aliases: they can have poor contrast after a mode switch.
        themes.term16-flat = {
          inherits = "term16_dark";
          "ui.text" = "default";
          "ui.cursor" = mode "default";
          "ui.cursor.primary" = mode "default";
          "ui.cursor.secondary".modifiers = [ "reversed" ];
          "ui.cursorline.primary".bg = "default";
          "ui.help" = {
            fg = "default";
            bg = "default";
          };
          "ui.linenr".fg = "default";
          "ui.linenr.selected" = {
            fg = "default";
            modifiers = [ "bold" ];
          };
          "ui.menu" = {
            fg = "default";
            bg = "default";
          };
          "ui.popup".bg = "default";
          "ui.selection".modifiers = [ "reversed" ];
          "ui.statusline".fg = "default";
          "ui.statusline.inactive".fg = "default";
          "ui.statusline.normal" = mode "green";
          "ui.statusline.insert" = mode "cyan";
          "ui.statusline.select" = mode "yellow";
          "ui.virtual".bg = "default";
          "ui.virtual.inlay-hint" = {
            fg = "default";
            modifiers = [ "italic" ];
          };
          comment = {
            fg = "default";
            modifiers = [ "italic" ];
          };
          variable = "default";
          hint = "default";
          debug = "default";
          # Nothing in 16 colors is close enough to the background to draw these as
          # the hairlines noctalia's theme does.
          "ui.gutter.selected" = { };
          "ui.virtual.ruler" = { };
        };

        ignores = [
          ".obsidian/"
          ".direnv/"
          ".envrc"
        ];

        settings = {
          # Off-desktop fallback; ./desktop/noctalia.nix overrides it.
          theme = lib.mkDefault "term16-flat";

          editor = {
            bufferline = "multiple";
            color-modes = true;
            rulers = [ 120 ];
            line-number = "relative";
            end-of-line-diagnostics = "hint";
            cursor-shape = {
              normal = "block";
              insert = "bar";
              select = "underline";
            };
            indent-guides.render = true;
            file-picker.hidden = false;
            statusline.left = [
              "mode"
              "spinner"
              "version-control"
              "file-name"
              "read-only-indicator"
              "file-modification-indicator"
            ];
            inline-diagnostics.cursor-line = "error";
          };
        };
      };

      home.sessionVariables = {
        EDITOR = lib.mkDefault "hx";
        VISUAL = lib.mkDefault "hx";
      };
    };

    # Desktop-only: srv-01 would build ltex-ls-plus (a JRE-backed closure) to run
    # nothing, and a `languages` block naming absent servers only produces
    # "language server not found" on every open.
    helixLanguages =
      { pkgs, ... }:
      {
        imports = [ config.homeManager.modules.helix ];
        programs.helix = {
          extraPackages = with pkgs; [
            marksman
            ltex-ls-plus
            yaml-language-server
            prettier
            dprint
            nixfmt
            nil
            gotools
            gopls
            ruff
            tofu-ls
            (python3.withPackages (ps: [
              ps.python-lsp-server
              ps.pylsp-mypy
            ]))
          ];

          languages = {
            language = [
              {
                name = "markdown";
                language-servers = [
                  "marksman"
                  "ltex-ls-plus"
                ];
                formatter = {
                  command = "dprint";
                  args = [
                    "fmt"
                    "--stdin"
                    "md"
                  ];
                };
                auto-format = true;
              }
              {
                name = "nix";
                formatter.command = "nixfmt";
                auto-format = true;
              }
              {
                name = "go";
                auto-format = true;
                formatter.command = "goimports";
              }
              {
                name = "yaml";
                auto-format = true;
                formatter = {
                  command = "prettier";
                  args = [
                    "--parser"
                    "yaml"
                  ];
                };
              }
              {
                name = "python";
                language-servers = [
                  "ruff"
                  "pylsp"
                ];
                auto-format = true;
              }
              {
                name = "hcl";
                language-id = "opentofu";
                scope = "source.hcl";
                file-types = [
                  "tf"
                  "tofu"
                  "tfvars"
                ];
                auto-format = true;
                comment-token = "#";
                block-comment-tokens = {
                  start = "/*";
                  end = "*/";
                };
                indent = {
                  tab-width = 2;
                  unit = "  ";
                };
                language-servers = [ "tofu-ls" ];
              }
            ];
            language-server = {
              yaml-language-server.config.yaml = {
                completion = true;
                validation = true;
                hover = true;
                schemas = {
                  "https://json.schemastore.org/github-workflow.json" = ".github/workflows/*.{yml,yaml}";
                  "https://raw.githubusercontent.com/ansible-community/schemas/main/f/ansible-tasks.json" =
                    "roles/{tasks,handlers}/*.{yml,yaml}";
                  kubernetes = [
                    "*deployment*.yaml"
                    "*service*.yaml"
                    "*configmap*.yaml"
                    "*secret*.yaml"
                    "*pod*.yaml"
                    "*namespace*.yaml"
                    "*ingress*.yaml"
                  ];
                  "https://raw.githubusercontent.com/SchemaStore/schemastore/master/src/schemas/json/kustomization.json" =
                    [
                      "*kustomization.yaml"
                      "*kustomize.yaml"
                    ];
                };
              };
              pylsp.config.pylsp = {
                plugins.pylsp_mypy.enabled = true;
                plugins.pylsp_mypy.live_mode = true;
              };
              ruff = {
                command = "ruff";
                args = [ "server" ];
              };
              tofu-ls = {
                command = "tofu-ls";
                args = [ "serve" ];
              };
            };
          };
        };
      };
  };

}
