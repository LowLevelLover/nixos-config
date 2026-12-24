{ config, lib, pkgs-stable, pkgs-unstable, ... }:

# greetd + Noctalia Greeter login screen (replaces SDDM).
let
  # From unstable because Noctalia itself tracks its newest build, and the two
  # talk to each other through the greeter's `--sync` helper.
  greeter = pkgs-unstable.noctalia-greeter;

  # Runs the greeter on the iGPU alone unless a monitor hangs off the dGPU:
  # the internal panel (eDP-1) is on the iGPU, and opening the dGPU (or
  # NVIDIA's EGL vendor) would wake it out of RTD3 while the login screen sits
  # there. cardN numbering isn't stable and the by-path names contain ':',
  # WLR_DRM_DEVICES' separator, so resolve the node from the PCI address.
  # Falls back to wlroots' own GPU pick (external screen on the dGPU, MUX in
  # dGPU mode).
  launcher = pkgs-stable.writeShellScript "noctalia-greeter-launch" ''
    igpu=/sys/bus/pci/devices/0000:00:02.0
    card=
    for _ in {1..50}; do # i915 can still be probing when greetd starts
      for c in "$igpu"/drm/card[0-9]*; do
        [ -e "$c" ] && card=''${c##*/}
      done
      [ -n "$card" ] && break
      ${pkgs-stable.coreutils}/bin/sleep 0.2
    done

    dgpu_out=
    for s in /sys/bus/pci/devices/*/drm/card[0-9]*/card*-*/status; do
      case $s in "$igpu"/*) continue ;; esac
      read -r st 2>/dev/null <"$s" && [ "$st" = connected ] && dgpu_out=1
    done

    if [ -n "$card" ] && [ -z "$dgpu_out" ]; then
      export WLR_DRM_DEVICES=/dev/dri/$card
      ${lib.concatStringsSep "\n  " (
        lib.mapAttrsToList (n: v: "export ${n}=${lib.escapeShellArg v}") (import ./no-nvidia-env.nix)
      )}
    fi

    # PAM's environment already carries this; don't depend on it to find
    # Hyprland's session file.
    export XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}
    exec ${greeter}/bin/noctalia-greeter-session "$@"
  '';
in
{
  # Also sets up /var/lib/noctalia-greeter, accounts-daemon (user avatars) and
  # the pkexec wrapper that Noctalia's greeter sync goes through.
  services.displayManager.noctalia-greeter = {
    enable = true;
    package = greeter;

    # Admin config only. No appearance keys on purpose: greeter.toml wins over
    # the sync.toml Noctalia writes, so they would mask the synced look.
    settings = {
      session.default = "Hyprland"; # desktop-entry Name=, not the file name
      user.default = "farzin"; # open on the password step
      cursor.size = 24;
    };

    # Same theme as the Hyprland session; the copy in ~/.local/share/icons
    # isn't readable by the greeter user.
    cursorTheme = {
      package = pkgs-stable.bibata-cursors;
      name = "Bibata-Modern-Amber";
    };

    # Lets Noctalia's auto-sync run without a password prompt. Covers only the
    # constrained appearance sync, from an active local session.
    passwordlessSyncUsers = [ "farzin" ];
  };

  # The session wrapper starts the greeter's bundled wlroots compositor.
  services.greetd.settings.default_session.command = "${launcher}";

  # greetd's module already defaults this to gnome-keyring.enable; pinned so
  # the login keyring keeps unlocking at login like it did under SDDM.
  security.pam.services.greetd.enableGnomeKeyring = true;
}
