{ ... }: {
  homeManager.modules.zsh =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      home.packages = [ pkgs.fzf ];

      programs = {
        zsh = {
          enable = true;
          enableCompletion = true;
          autosuggestion.enable = true;
          syntaxHighlighting.enable = true;
          history = {
            path = "${config.xdg.dataHome}/zsh/history";
            findNoDups = true;
          };
          initContent = lib.mkOrder 1100 ''
            # Load only fzf history search; leave completion to Carapace.
            FZF_CTRL_T_COMMAND="" FZF_ALT_C_COMMAND="" \
              source ${pkgs.fzf}/share/fzf/key-bindings.zsh

            autoload -Uz edit-command-line up-line-or-beginning-search down-line-or-beginning-search
            zle -N edit-command-line
            zle -N up-line-or-beginning-search
            zle -N down-line-or-beginning-search

            # Bind arrows in both normal and application cursor modes.
            () {
              local keymap
              for keymap in emacs viins; do
                bindkey -M "$keymap" '^O' edit-command-line
                bindkey -M "$keymap" $'\e[A' up-line-or-beginning-search
                bindkey -M "$keymap" $'\e[B' down-line-or-beginning-search
                bindkey -M "$keymap" $'\eOA' up-line-or-beginning-search
                bindkey -M "$keymap" $'\eOB' down-line-or-beginning-search
              done
            }
          '';
          shellAliases = import ./_lib/shell-aliases.nix { inherit config lib pkgs; };
        };

        carapace.enable = true;
      };
    };
}
