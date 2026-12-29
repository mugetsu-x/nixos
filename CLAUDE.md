# nixos-config

Flake-based NixOS config for four hosts and one user (`rennsemml`; `wparigger` on precision). `main-pc` is
the desktop: Hyprland on Wayland, NVIDIA, Catppuccin Macchiato Blue everywhere.
`home-server` is a headless ThinkBook that runs the NAS-side services (plan in
`nas/`; install + deploy in `nas/build/issues/06-home-server-host.md`). `xps13` is
the private laptop (Dell XPS 13 9333): main-pc's desktop without NVIDIA, gaming,
Docker and Zed, on a LUKS-encrypted disk. `precision` is the work laptop
(Dell Precision 7680, Intel + NVIDIA) and the base for a hardening demo to the
company's IT: TODO.md section 7, including when it must leave this public repo.

Remote: `git@github.com:mugetsu-x/nixos.git`. CI runs `nix flake check --no-build`
on every push (`.github/workflows/check.yml`).

Planned work lives in [TODO.md](TODO.md) — read it before starting something new,
and keep it updated as items land.

## Rebuild

```
nixre     # alias for: sudo nixos-rebuild switch --flake ~/nixos-config
          # (no #host: it picks the configuration named after the hostname,
          # so the same alias works on main-pc and on xps13's own checkout)
nixhome   # alias for: cd ~/nixos-config

# home-server: pushed from main-pc, built here, no checkout on the server
nixos-rebuild switch --flake .#home-server --target-host root@<ip>
```

Both aliases are defined in `home/modules/shell.nix`, not in a shell rc file.

Channel: nixpkgs `nixos-26.05`, home-manager `release-26.05` (pinned to follow
nixpkgs). On main-pc `system.stateVersion` and `home.stateVersion` are both
`25.05`; home-server, xps13 and precision are `26.05` (installed fresh). Do not bump any of these to
"update": they are compatibility markers.

## Layout

```
flake.nix              inputs + nixosConfigurations (main-pc, home-server, xps13, precision) via mkHost
hosts/main-pc.nix      host entrypoint: imports modules/, wires home-manager
hosts/home-server.nix  headless server entrypoint: base.nix + modules/server/
hosts/home-server-hardware.nix  its filesystems (by label) + kernel modules
hosts/xps13.nix        private laptop entrypoint: the desktop modules + laptop.nix + sshd
hosts/xps13-hardware.nix  its LUKS volume, filesystems (by label), Intel bits
hosts/precision.nix    work laptop entrypoint: xps13's modules + fwupd, bolt; sets local.user
hosts/precision-hardware.nix  kernel modules, Intel + NVIDIA PRIME offload
hosts/precision-disk.nix  its whole disk layout (disko): LUKS2 -> LVM -> swap + btrfs
modules/               system-level (NixOS options)
  hardware.nix         disk UUIDs, kernel modules — machine-specific, rarely touched
  nvidia.nix           nvidia open driver + Wayland env vars
  hyprland.nix         the Hyprland session + portals, shared by every desktop host
  laptop.nix           xps13, precision: power profiles, thermald, upower, zram, fstrim
  base.nix             shared by every host: bootloader, nix/gc, locale, keyboard, user
                       (`local.user` names the account; never hardcode it in shared modules)
  common.nix           desktop layer (main-pc, xps13, precision): NetworkManager, audio, bluetooth, fonts
  secure-boot.nix      precision only: lanzaboote, own Secure Boot keys (setup steps in the file)
  hibernate.nix        precision only: suspend, then hibernate after 30 min (PIN again)
  login.nix            greetd + regreet greeter, UWSM-managed Hyprland session
  gaming.nix           steam (+ GE-Proton), gamemode, gamescope
  secrets.nix          sops-nix: machine age key, declared secrets (see below)
  brain-secrets.nix    the brain's API keys (secrets/brain.yaml), for every enrolled
                       workstation; import it only after enrolling the host
  immich-ml.nix        main-pc's spare-GPU ML worker for home-server's Immich;
                       not started at boot (`systemctl start docker-immich-machine-learning`)
  server/              home-server only: headless (sshd, no sleep), networking
                       (Ethernet → Wi-Fi failover), nvidia (compute), secrets,
                       tailscale (plain tailnet node, key from sops),
                       storage (NFS mounts), media/arr/immich/paperless/homepage,
                       mealie (recipes and shopping list for the brain's diet area),
                       suwayomi (manga; the jailbroken Kindle reads it over Wi-Fi),
                       yamtrack (log and backlog of what was watched, read, played),
                       brain-inbox (Telegram capture bot for the brain),
                       restic (backups: Google Drive, and a USB disk once it is there),
                       alerting (a failed backup unit messages Telegram),
                       enshrouded (game server — the one public port)
home/
  rennsemml.nix        home-manager entrypoint for main-pc: imports home/modules/
  xps13.nix            home-manager entrypoint for xps13 (no gaming, no Zed)
  precision.nix        home-manager entrypoint for precision (xps13's set + Zed)
  modules/             user-level (home-manager options)
    packages.nix       home.packages — the big app/CLI list
    shell.nix          zsh (aliases live here) + starship prompt
    wayland.nix        links the shared dotfiles/ into ~/.config; waybar/hyprpaper/mako,
                       hyprlock, hypridle
    desktop-main-pc.nix  main-pc's host dotfiles (dotfiles/hosts/main-pc/) + mpvpaper
    desktop-xps13.nix    xps13's host dotfiles (dotfiles/hosts/xps13/) + brightnessctl
    desktop-precision.nix  precision's host dotfiles (dotfiles/hosts/precision/) + brightnessctl
    services.nix       cliphist, udiskie, blueman-applet, polkit-gnome + the
                       hand-written bt-autoconnect unit
    neovim.nix         stock Neovim, no config: the TTY fallback editor
    zed.nix            Zed — the primary editor. Nix-pinned node + LSP binaries
    claude.nix         symlinks claude/ (skills, settings, workspace rules) into place
    brain.nix          Obsidian + `brain-sync` (timer: commit, rebase, push) for the ~/brain
                       vault, a separate private repo (mugetsu-x/brain), and the work repo;
                       the vault's rules are in ~/brain/CLAUDE.md
    ssh-github-443.nix   xps13, precision: GitHub SSH over port 443 (some networks block 22)
    dev.nix            baseline dev toolchain (node, pnpm, tsc, psql, httpie)
    chrome.nix         google-chrome + Wayland .desktop override + default browser
    swayimg.nix        image viewer + the image/* mime defaults (see below)
    media.nix          mpv (video) + okular (PDF) mime defaults
    office.nix         LibreOffice + the Word/Excel/PowerPoint mime defaults
    dolphin.nix        XDG applications.menu so KDE apps see mime defaults
    theme.nix          GTK/Qt theming, cursor, qt6ct palette
    pwas.nix           Chrome --app= desktop entries (Teams, Outlook, Notion, ...)
    gaming.nix         mangohud, vulkan-tools (system half is modules/gaming.nix)
  lib/
    ts-packages.nix    the shared LSP/formatter list (Zed; see zed.nix)
  dotfiles/            raw config files, sourced verbatim by wayland.nix
    hypr/ kitty/ mako/ waybar/ wofi/   (swayimg/ is linked by swayimg.nix)
    hosts/<host>/      the per-machine parts: hyprland.conf (linked as hypr/host.conf
                       and sourced by hypr/hyprland.conf), hyprpaper.conf, waybar.jsonc
                       (linked as waybar/config.jsonc; includes waybar/common.jsonc)
claude/                Claude Code config, symlinked live by home/modules/claude.nix
  skills/              user-level skills: unmodified copies of the 27 published skills in
                       github.com/mattpocock/skills (the list in its .claude-plugin/plugin.json);
                       to update, copy those folders over these again
  settings.json        global Claude Code settings
  hooks/               google-guard.sh: allowlist for the Gmail and Google Calendar
                       connectors (PreToolUse hook in settings.json)
  workspace-CLAUDE.md  house rules for every project under ~/workspace
.sops.yaml             sops recipients (public age keys) per secrets file
secrets/               sops-encrypted YAML — ciphertext only, safe in a public repo
templates/nextjs/      `nix flake init -t ~/nixos-config#nextjs` — project scaffold
keyboards/             QMK keymap backups + the script that writes precision's Q8 —
                       not applied by Nix, see below
```

## Where things go

- **New CLI tool or GUI app** → `home/modules/packages.nix`.
- **System service, driver, hardware, boot** → `modules/`.
- **Anything scoped to my user** → `home/modules/`.
- **Hyprland/waybar/kitty/wofi/mako tweaks** → edit the file in `home/dotfiles/`
  directly. These are plain config files symlinked in by `wayland.nix`; you do
  not need to touch Nix to change a keybind or a bar module. Shared files are in
  `hypr/` and `waybar/`; anything naming a monitor, the tablet or the touchpad is
  in `home/dotfiles/hosts/<host>/`.
- **Something that should run in the background** → prefer a home-manager module
  (`services.foo.enable`) over `exec-once` in `hyprland.conf` or a hand-written
  `systemd.user.services` block. See below.
- **Shell alias** → `shellAliases` in `home/modules/shell.nix`.
- **Password, token, API key** → `sops secrets/main-pc.yaml`, then declare it as
  `sops.secrets.<name>` and point the service at `config.sops.secrets.<name>.path`.
  **Never** a literal in a `.nix` file — the repo is public. See "Secrets" below.
- **Claude Code skill / settings / workspace rules** → edit the file in
  `claude/` directly. It is symlinked live into `~/.claude` and `~/workspace`
  (see `home/modules/claude.nix`), so changes are picked up with no rebuild.

## Conventions that matter

- **home-manager runs as a NixOS module**, not standalone. `useGlobalPkgs` and
  `useUserPackages` are both `true`, so user packages land in
  `/etc/profiles/per-user/rennsemml/bin`, **not** `~/.nix-profile/bin`. If
  something references `~/.nix-profile`, it is stale.
- `backupFileExtension = "hm-bak"` — home-manager will move conflicting files to
  `*.hm-bak` instead of failing the switch.
- `allowUnfree = true` is set once in `modules/base.nix` and inherited by
  home-manager via `useGlobalPkgs`. Don't re-declare it in `home/`.
- Nix files are formatted with **nixfmt-rfc-style** (the `nixfmt` binary).
- **No editor is allowed to download its own language servers.** Zed's built-in
  downloader fetches dynamically linked binaries that have no `ld.so` to link
  against on NixOS: they fail, sometimes silently, and you get an editor with no
  types. Every LSP comes from Nix. See "Development" below.
- **Neovim is stock** — no plugins, no `init.lua`, no language servers; just
  the upstream defaults plus the `vi`/`vim`/`vimdiff` aliases. It is the TTY
  fallback editor, not a project.
- Theming is Catppuccin **Macchiato, Blue accent**, dark. Palette hexes are
  duplicated in `theme.nix` (Qt colors), `shell.nix` (starship), and the waybar/
  kitty/wofi dotfiles — a color change touches several files.
- `nix.gc` runs weekly, deleting generations older than 14 days; boot menu is
  capped at 20 entries.
- **Background apps are systemd user units, not `exec-once`.** waybar, hyprpaper,
  hypridle, cliphist, udiskie, blueman-applet and the polkit agent
  (polkit-gnome) are enabled via their home-manager modules; mako is D-Bus
  activated. `hyprland.conf` has **no** `exec-once` at all. Debug them with
  `journalctl --user -u waybar` etc., not by hunting for stray processes.
- **hypridle dies without a config file.** Like the others, its `settings` is
  left empty and `home/dotfiles/hypr/hypridle.conf` is linked in instead — but
  unlike them, no file at all is fatal: it aborts with `Could not find config`
  and `Restart=always` turns that into a core dump every 10s.
- These modules generate a config file *only* when their `settings` option is
  non-empty. We deliberately leave `settings` unset so the raw files in
  `home/dotfiles/` remain the source of truth. If you ever set `settings`, it
  will collide with the `xdg.configFile` link in `wayland.nix`.

## Development

TypeScript, fullstack. **Zed** is the primary editor and, on main-pc, `$EDITOR`/
`$VISUAL` (an `editor` wrapper in `zed.nix`: `zeditor --wait` when
`WAYLAND_DISPLAY`/`DISPLAY` is set, nvim on a bare TTY); stock Neovim is
`$EDITOR` outright on xps13, which has no Zed. VSCode and Cursor were
deliberately removed.

**Adding a language server** — one place: `home/lib/ts-packages.nix`. `zed.nix`
imports that list, so the package lands on Zed's PATH. Then wire it up:

- Zed → an `lsp.<name>.binary` entry in `zed.nix` with **both `path` and
  `arguments`**.

Neovim is stock and has no language servers; they all live in Zed.

**Setting `binary.path` in Zed discards the adapter's default arguments.** You
must supply them yourself. Anything built on `vscode-languageserver` (vtsls,
eslint, tailwind) needs `--stdio`; marksman needs `server`; nixd defaults to
stdio. Get this wrong and the server launches and dies on the spot —

```
Error: Connection input stream is not set ... set '--stdio'
ERROR [lsp] cannot read LSP message headers
```

— which presents as an editor with no hover types and no diagnostics, with the
real cause buried in `~/.local/share/zed/logs/Zed.log`. **That log is the first
place to look whenever Zed "works but has no types".**

Zed will otherwise download its own server (and its own Node) and it will not run.
`node.path`/`node.npm_path` in `zed.nix` exist for exactly this reason — do not
remove them "because Zed bundles Node".

`load_direnv = "direct"` in `zed.nix` is what makes Zed's language servers see a
project's devShell. Without it, a project pinning its own Node version is ignored
by the editor even though the terminal has it right.

**Toolchain layering.** `home/modules/dev.nix` puts `node`, `pnpm`, `tsc`, `psql`
and `httpie` in the user profile as a baseline, so a bare shell — and any AI agent
spawned into one — is never toolchain-less. Per-project versions come from a flake
devShell loaded by direnv and shadow the global ones.

**Starting a project.** Order matters: `create-next-app` refuses to run in a
non-empty directory, so scaffold the app *first* and layer the Nix template on
top. Step 1 runs on the global toolchain from `dev.nix`, which is the whole
reason it exists.

```
mkdir ~/workspace/foo && cd ~/workspace/foo
pnpm create next-app .                    # global pnpm — no devShell yet
nix flake init -t ~/nixos-config#nextjs   # adds flake.nix, .envrc, compose.yaml, .env.example
echo ".direnv/" >> .gitignore
direnv allow                              # once; afterwards `cd` is enough
cp .env.example .env && docker compose up -d   # Postgres 16 on :5432
```

The template deliberately ships **no** `.gitignore` — `create-next-app` writes
one, and `nix flake init` refuses to overwrite an existing file.

`docker compose down -v` wipes the database. The volume is project-scoped, so
resetting is free.

## Secrets

sops-nix. Secrets are encrypted in `secrets/*.yaml`, decrypted at activation into
`/run/secrets/<name>` (ramfs — never on disk, never in the Nix store).
`.sops.yaml` lists who can decrypt each file:

- **Walter's personal age key**, `~/.config/sops/age/keys.txt` — the master key:
  editing secrets, and re-encrypting for a new or rebuilt machine. **Must** be
  backed up off both machines (password manager + paper). Lose it *and* every machine key and
  the secrets are gone — regenerable, except the restic password, which therefore
  also lives in the password manager.
- **main-pc's machine key**, `/var/lib/sops-nix/key.txt` (root-only). main-pc has
  no sshd and so no SSH host key; this is a plain age key. It was created by hand:
  sops-nix's `generateKey` only runs once at least one secret is declared, so on
  a fresh install the first rebuild does it, but not on a config with zero secrets.
- **home-server's SSH host key**, `/etc/ssh/ssh_host_ed25519_key`, converted with
  `ssh-to-age`. Nothing to back up, but a reinstall means a new key: re-enrol it
  (`ssh-keyscan -t ed25519 home-server | nix run nixpkgs#ssh-to-age`) and
  `sops updatekeys secrets/home-server.yaml`.

`secrets/brain.yaml` is the one file shared between workstations: the API keys
the brain needs (`modules/brain-secrets.nix`). Its recipients are Walter's key,
main-pc's machine key and, once enrolled, each laptop's SSH host key.

Edit: `sops secrets/main-pc.yaml`. New recipient: add it to `.sops.yaml`, then
`sops updatekeys secrets/<file>.yaml`. Smoke test after any key change:
`cat /run/secrets/canary` (readable by rennsemml only).

## Non-obvious bits

- **precision enforces Secure Boot; never switch it to a config without
  `modules/secure-boot.nix`.** That puts back an unsigned boot loader and the
  laptop stops booting until Secure Boot is turned off in the firmware.
  Check with `sbctl verify` (kernels under `EFI/nixos` are always "not signed").
- **Umlauts and ß live in the keyboard's firmware, not in this repo.** The layout
  is `us(altgr-intl)`, which puts `ä ö ü ß` on the third level of `q p y s`,
  reached by holding **Right Alt**. The Keychron Q8 Pro (Alice) has no right Alt,
  so **Fn2 is remapped to `KC_RALT` in QMK** — that remap is the *only* reason
  umlauts work, and it lives in the board's EEPROM. Windows additionally accepts
  `Ctrl+Alt` as an AltGr stand-in; **xkb does not** — every `lv3:` option in
  xkeyboard-config is a single key, so there is nothing to configure here for it.
  `hardware.keyboard.qmk.enable` in `modules/common.nix` only installs the udev
  rules that let the Keychron Launcher reach the board over WebHID from Chrome;
  it does not carry the mapping. A firmware update or factory reset wipes the
  EEPROM and umlauts stop working — restore by importing
  `keyboards/q8-pro-knob.json` in the Launcher (cable mode only; Bluetooth and
  the 2.4 GHz dongle cannot flash). That file is a byte-exact export, deliberately
  not reformatted. Note `wev` reports Fn2 as `ISO_Level3_Shift`, not `Alt_R` —
  that is correct, `altgr-intl` converts right Alt into the level-3 chooser, and
  it is also why right Alt sets Mod5 and cannot collide with the `ALT` binds in
  `hyprland.conf`.
- **precision's Keychron Q8 (plain, knob) carries the same layout, written by a
  script, not the Launcher.** The Launcher rejects the Pro's export on it
  ("invalid configuration": the file carries the Pro's product id), and the plain
  Q8's older firmware (VIA protocol 10) numbers its keycodes differently.
  `keyboards/q8-knob-apply.js` translates `q8-pro-knob.json` and writes it over
  VIA's raw-HID protocol. After a factory reset or firmware update, restore with
  the board on its cable: `node keyboards/q8-knob-apply.js` (dry run, lists the
  changes), then `--write`. A firmware update may change the numbering; the
  script stops if the protocol version is no longer 10. The Pro's Bluetooth and
  battery keys become transparent. `keyboards/q8-knob-stock.json` is the factory
  keymap, for reference only (a factory reset, Fn+J+Z held, brings it back). On
  precision the board is exempt from `lv3:caps_switch` (`device` blocks in
  `hosts/precision/hyprland.conf`), so its Caps Lock key, top right where
  Backspace was, is a real Caps Lock.
- **Two monitors, stacked vertically.** The AW3423DWF is a 3440x1440 ultrawide at
  `0x0`; the P2426H is a 1920x1080 panel *below* it at `760x1440` (centred under
  it), **not** to its right. Waybar is pinned to the P2426H alone via `"output"`
  in `hosts/main-pc/waybar.jsonc` — drop that key and you get a bar on every output.
- **Monitors are matched by EDID description, never by connector name.**
  hyprland.conf (`desc:`), hyprpaper.conf (`desc:`), waybar (`"output"`) and the
  mpvpaper unit all use strings like `Dell Inc. DELL P2426H FHVRYD4`. NVIDIA
  driver updates renumber DP-n (615.78 turned DP-2/DP-4 into DP-1/DP-3), and a
  stale name fails silently: auto layout side by side at 60 Hz, no bar, black
  wallpaper. `hyprctl monitors` prints each description.
- **The Wacom Intuos S needs no driver package.** Kernel `wacom` module +
  libinput; Hyprland lists it under `hyprctl devices` → Tablets. The only config
  is `input:tablet` in `hyprland.conf`: bound to the P2426H by `desc:`, with a
  16:9 `active_area_*` slice so the 16:10 tablet does not distort. Do not add
  OpenTabletDriver or `services.xserver.wacom` — the former fights the kernel
  driver, the latter is X11-only.
- **Hyprland carries two local patches** (`modules/patches/`, applied in
  `hosts/main-pc.nix`), so it compiles locally. The second makes the pen's side
  buttons bindable as `mouse:331` (lower) / `mouse:332` (upper) — stock Hyprland
  only forwards them to the app; the lower one is bound to undo in
  `hyprland.conf`. The first: stock Hyprland sends
  `wl_pointer.motion` alongside the tablet's own motion events while the pen
  hovers; Chrome reports both, and Microsoft Whiteboard flips to its mouse tool
  after every stroke. The patch suppresses pointer motion for a client that has
  the pen in proximity. If a Hyprland bump breaks a patch, rebase or drop it —
  the symptom of it missing is "only the first pen stroke draws".
- Monitor **refresh rates are pinned explicitly** (165 Hz / 120 Hz). Do not
  "simplify" these back to `preferred`: the EDID-preferred mode is 60 Hz on both
  panels, so `preferred` silently costs you the high refresh rate.
- Chrome and all PWAs are launched with `--ozone-platform-hint=wayland`. The
  Gemini PWA additionally uses a separate `--user-data-dir` so it has its own
  Google login, isolated from the main Chrome profile.
- `nix-claude-code` is a third-party flake input, installed as a *system* package
  in `hosts/main-pc.nix` and passed through `specialArgs`. It is pinned with
  `inputs.nixpkgs.follows = "nixpkgs"` — without that it drags in a second, full
  nixos-unstable nixpkgs. Keep the `follows`.
- **Claude Code config is symlinked *out of store*** (`mkOutOfStoreSymlink` in
  `home/modules/claude.nix`), pointing at `~/nixos-config/claude/` in the live
  working tree, not a `/nix/store` copy. This is deliberate: a store copy is
  read-only and Claude Code writes back to `settings.json` (e.g. `/config`),
  which would fail. The trade-off is the symlink resolves to a fixed path, so
  the repo must stay at `~/nixos-config`. Only `skills/`, `settings.json` and
  the workspace rules are managed; credentials/sessions/memory under `~/.claude`
  are left alone. `settings.json` is the exception to `home.file`: it is a
  direct `ln -s` made by an activation step, because Claude Code follows only
  the first hop of home-manager's link chain and then fails to write with
  `EROFS` (`/model` and `/config` can't save).
- **On precision, `model` and `effortLevel` in `claude/settings.json` do nothing
  at startup.** The work account's managed settings (`~/.claude/remote-settings.json`,
  fetched and signed, not ours to edit) set Sonnet at medium effort and outrank
  user settings. Fable is on their allowed list, so the `claude` alias in
  `shell.nix` passes `--model fable --effort high`, which does win. Anything that
  starts Claude Code without the interactive shell (a script, a unit) gets Sonnet.
- The bluetooth auto-connect user service is a shell script built inline with
  `pkgs.writeShellScript` in `home/modules/services.nix`.
- **Zed's agent needs a Secret Service, and bare Hyprland has none.** Zed keeps
  API keys in the `org.freedesktop.secrets` D-Bus service. Without a provider it
  logs `Failed to authenticate provider: Anthropic: DBus error ... The name is
  not activatable` and silently cannot store credentials. `modules/keyring.nix`
  enables gnome-keyring for this, unlocked by PAM on the **greetd** service (not
  `login` — greetd is what actually authenticates you). `kwalletd6` being present
  is a red herring: it does not claim the freedesktop name.
- Zed's binary is **`zeditor`**, not `zed` (nixpkgs names it that way).
- **Chrome wins any mime type nothing else claims.** It is the only installed
  `.desktop` declaring `image/*`, `application/pdf` and friends, so a file type
  with no explicit default in `xdg.mimeApps.defaultApplications` silently opens
  in a browser tab. `swayimg.nix` exists partly to take `image/*` back. Check
  with `xdg-mime query default image/png`, not by reading the .desktop files.
- **Dolphin ignores `mimeapps.list` without an `applications.menu`.** KDE apps
  resolve defaults through KService's sycoca cache, which only registers apps
  reachable from `${XDG_MENU_PREFIX}applications.menu`. Bare Hyprland ships none,
  so "Open With" is empty and double-click ignores the defaults even though
  `xdg-mime query default` looks right. `dolphin.nix` provides a catch-all menu;
  run `kbuildsycoca6 --noincremental` if Dolphin still shows stale choices.
- **imv is the wrong image viewer here.** nixpkgs builds it without freeimage,
  and its other backends (libpng/libjpeg/libtiff/librsvg/libheif/libjxl/libnsgif)
  cover neither **webp** nor **bmp** — so the most common browser-download format
  simply fails to open. swayimg carries libwebp/libavif/libraw/openexr on top of
  the same set. Verify a viewer's real coverage with `ldd`/`buildInputs`, not the
  `MimeType=` line in its desktop entry: imv's advertises bmp it cannot decode.
- **Hyprland keybind keys are XKB keysym names, and a bad one fails silently.**
  Hyprland registers the bind and shows it in `hyprctl binds`, but it can never
  fire — `ESC` is not a keysym (`Escape`/`escape` is), so `bind = SUPER, ESC`
  looks correct and does nothing. If a bind is listed but dead, check the keysym
  name first.
