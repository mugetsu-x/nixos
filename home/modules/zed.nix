{
  config,
  pkgs,
  pkgs-unstable,
  ...
}:

let
  # $EDITOR/$VISUAL. Decided per call, not at login: a shell's environment is
  # fixed when it starts, but what matters is whether *this* invocation can
  # reach a compositor. Graphical session → Zed; bare TTY → Neovim in place.
  # Store paths, not bare names, so it still resolves under sudoedit's PATH.
  editor = pkgs.writeShellScript "editor" ''
    if [ -n "''${WAYLAND_DISPLAY-}" ] || [ -n "''${DISPLAY-}" ]; then
      exec ${config.programs.zed-editor.package}/bin/zeditor --wait "$@"
    fi
    exec ${config.programs.neovim.finalPackage}/bin/nvim "$@"
  '';

  # The language-server list — add a server there, not here.
  tsPackages = import ../lib/ts-packages.nix pkgs;

  # Zed's default behaviour is to download Node and its language servers itself.
  # Those are dynamically linked against an FHS layout that does not exist on
  # NixOS, so they either fail to start or fail silently, leaving you with an
  # editor that has no types. Every binary below is therefore pinned to the Nix
  # store.
  node = "${pkgs.nodejs_22}/bin/node";
  npm = "${pkgs.nodejs_22}/bin/npm";

  prettierd = {
    external = {
      command = "${pkgs.prettierd}/bin/prettierd";
      arguments = [ "{buffer_path}" ];
    };
  };
in
{
  programs.zed-editor = {
    enable = true;

    # The *only* thing in this config that comes from nixpkgs-unstable. Zed ships
    # a release a week; nixos-25.05 froze it at 0.189.5 and will never move. The
    # language servers below stay on stable on purpose — this is not a general
    # licence to pull packages from unstable.
    package = pkgs-unstable.zed-editor;

    # Puts the language servers on Zed's PATH. `vtsls` and the tailwind server
    # are Node scripts, so nodejs_22 (in this list) has to be there too.
    extraPackages = tsPackages;

    # NOTE: deliberately *not* using the `extensions` option. It compiles down to
    # `auto_install_extensions = { <each> = true; }` and clobbers that key in
    # userSettings, which leaves no way to mark an extension as unwanted. We need
    # that for `html` — see below — so the map is written out by hand instead.

    userSettings = {
      auto_install_extensions = {
        nix = true;
        catppuccin = true;
        dockerfile = true;
        toml = true;
        env = true;

        # Zed pulls the *latest* extension from a rolling registry. Under 0.189.5
        # the html extension (0.2.2) used a newer manifest syntax and failed:
        #   TOML parse error ... block_comment ... invalid type: map
        # Zed auto-installs it on sight of an HTML file, so it was pinned off.
        # Left off after the 1.12 bump because it was never needed — TSX/JSX/CSS/
        # Tailwind are built into Zed. Drop this line to try it again.
        html = false;
      };

      telemetry = {
        diagnostics = false;
        metrics = false;
      };

      theme = {
        mode = "dark";
        dark = "Catppuccin Macchiato";
        light = "Catppuccin Macchiato";
      };

      buffer_font_family = "JetBrainsMono Nerd Font Mono";
      buffer_font_size = 14;
      ui_font_size = 15;

      # Evaluate .envrc directly. Without this Zed's language servers run with
      # the ambient environment and miss the per-project devShell that direnv
      # loads, so a project pinning its own Node would be ignored.
      load_direnv = "direct";

      # Never let Zed fetch its own Node.
      node = {
        path = node;
        npm_path = npm;
      };

      # Overriding `binary.path` also throws away the arguments Zed's built-in
      # adapter would have passed, so every server has to be given its own. Miss
      # this and the server starts, gets no transport, and dies immediately:
      #   Error: Connection input stream is not set ... set '--stdio'
      #   ERROR [lsp] cannot read LSP message headers
      # which surfaces as an editor with no diagnostics and no hover types.
      # Anything built on vscode-languageserver (vtsls, eslint, tailwind) needs
      # --stdio; marksman needs its `server` subcommand; nixd speaks stdio by
      # default.
      lsp = {
        vtsls.binary = {
          path = "${pkgs.vtsls}/bin/vtsls";
          arguments = [ "--stdio" ];
        };
        eslint.binary = {
          path = "${pkgs.vscode-langservers-extracted}/bin/vscode-eslint-language-server";
          arguments = [ "--stdio" ];
        };
        tailwindcss-language-server.binary = {
          path = "${pkgs.tailwindcss-language-server}/bin/tailwindcss-language-server";
          arguments = [ "--stdio" ];
        };
        nixd.binary.path = "${pkgs.nixd}/bin/nixd";
        marksman.binary = {
          path = "${pkgs.marksman}/bin/marksman";
          arguments = [ "server" ];
        };
      };

      format_on_save = "on";

      languages =
        let
          web = {
            format_on_save = "on";
            formatter = prettierd;
          };
        in
        {
          TypeScript = web;
          TSX = web;
          JavaScript = web;
          JSX = web;
          JSON = web;
          JSONC = web;
          CSS = web;
          HTML = web;
          Markdown = web;
          YAML = web;

          Nix = {
            # The nix extension ships nil; we use nixd, and nixfmt to match the
            # repo formatter (see CLAUDE.md).
            language_servers = [
              "nixd"
              "!nil"
            ];
            format_on_save = "on";
            formatter.external = {
              command = "${pkgs.nixfmt}/bin/nixfmt";
              arguments = [ ];
            };
          };
        };

      terminal = {
        shell.program = "${pkgs.zsh}/bin/zsh";
        font_size = 13;
      };

      # The agent panel. Sign-in is interactive on first launch — pick the
      # provider and model there; nothing here touches credentials.
      agent.enabled = true;
    };
  };

  # Zed is $EDITOR/$VISUAL wherever it is installed (main-pc; xps13 has no Zed
  # and keeps nvim), falling back to nvim without a display — see `editor`
  # above. `--wait` blocks until the tab is closed — without it `git commit`
  # and sudoedit see the editor exit at once and read back an untouched file.
  # Neovim's defaultEditor would set both to nvim at the same priority and
  # collide, so it is switched off here.
  programs.neovim.defaultEditor = false;
  home.sessionVariables = {
    EDITOR = "${editor}";
    VISUAL = "${editor}";
  };
}
