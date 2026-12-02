# The TypeScript/web language servers and formatters, in one place.
#
# Consumed by the Zed module (Neovim is stock and has no language servers). Zed
# is not allowed to download its own servers: its settings point at these
# binaries explicitly (see home/modules/zed.nix). Servers
# fetched at runtime are dynamically linked against an FHS layout that does not
# exist on NixOS, so they would fail to start.
#
# Usage: `tsPackages = import ../lib/ts-packages.nix pkgs;`
pkgs: with pkgs; [
  # Runtime. Editors shell out to this for the TS server and for prettier.
  nodejs_22
  typescript

  # TypeScript / web
  vtsls
  vscode-langservers-extracted # html, cssls, jsonls, eslint
  tailwindcss-language-server
  prettierd

  # Nix
  nixd # language server
  nixfmt # the "nixfmt" binary (RFC style; was nixfmt-rfc-style) — repo formatter, see CLAUDE.md

  # Markdown
  marksman
]
