{ pkgs, ... }: {
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    history.size = 10000;

    shellAliases = {
      # NicOs worflow
      # No #host: nixos-rebuild picks the configuration named after the hostname.
      nixre = "sudo nixos-rebuild switch --flake ~/nixos-config";
      nixhome = "cd ~/nixos-config";

      # Claude Code. The flags repeat claude/settings.json on purpose: on precision
      # the organisation's managed settings start every session on Sonnet at
      # medium effort and outrank settings.json, but not the command line.
      claude = "claude --model fable --effort high";
      # The aliases below expand `claude` again, so they get the same flags.
      nixai = "cd ~/nixos-config && claude";
      brainai = "cd ~/brain && claude";
      sportai = "cd ~/brain/sport && claude";
      dietai = "cd ~/brain/diet && claude";
      workai = "cd ~/workspace/skadii && claude";

      # Editors
      svi = "sudo -e"; # sudoedit → uses $EDITOR (Zed on main-pc, nvim on xps13)
      nvi = "nvim"; # same behavior as vi

      # Tools
      pdf = "okular";
      lgit = "lazygit";
      ldocker = "lazydocker";

      # Enshrouded on home-server runs only on demand (modules/server/enshrouded.nix).
      # Starting also pulls any game update first.
      enshrouded-up = "ssh root@192.168.0.73 systemctl start podman-enshrouded";
      enshrouded-down = "ssh root@192.168.0.73 systemctl stop podman-enshrouded";
      enshrouded-status = "ssh root@192.168.0.73 systemctl is-active podman-enshrouded";
    };
  };

  programs.starship = {
    enable = true;
    settings = {
      scan_timeout = 10;
      palette = "catppuccin_macchiato";
      palettes.catppuccin_macchiato = {
        text = "#cad3f5";
        green = "#a6da95";
        blue = "#8aadf4";
        red = "#ed8796";
        yellow = "#eed49f";
      };
      directory = {
        style = "bold green";
        read_only = " ";
        format = "[$path]($style) ";
      };
      git_branch = {
        symbol = " ";
        style = "blue";
      };
      git_status = {
        format = "([$all_status$ahead_behind]($style)) ";
        style = "yellow";
      };
      character = {
        success_symbol = "[❯](green)";
        error_symbol = "[❯](red)";
        vicmd_symbol = "[❮](blue)";
      };
    };
  };
}

