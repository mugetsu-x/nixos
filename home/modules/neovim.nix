{ lib, ... }:

# Stock Neovim: no plugins, no init.lua, no language servers — just the
# defaults. It is the TTY fallback for $EDITOR on main-pc (see `editor` in
# zed.nix) and $EDITOR outright on xps13. Zed is the editor for real work.
{
  programs.neovim = {
    enable = true;
    # Off wherever Zed is installed — zed.nix sets EDITOR/VISUAL to it instead.
    defaultEditor = lib.mkDefault true;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;

    # Nothing needs a Ruby or Python plugin host; skip pulling them in.
    withRuby = false;
    withPython3 = false;
  };
}
