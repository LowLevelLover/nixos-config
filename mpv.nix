{ pkgs-stable, ... }:

# mpv: native-Wayland video player with VA-API decoding on the Intel iGPU.
# Settings live in ~/.config/mpv/mpv.conf (stowed from ~/dotfiles).
let
  noNvidiaEnv = import ./no-nvidia-env.nix;

  # mpv's Vulkan/EGL setup would load NVIDIA's ICD and vendor library, which
  # wakes the dGPU out of RTD3 for the whole playback. --set-default leaves
  # room to override them by hand when the dGPU is really wanted.
  mpv = pkgs-stable.mpv.override {
    scripts = [ pkgs-stable.mpvScripts.mpris ]; # media controls in Noctalia
    extraMakeWrapperArgs = builtins.concatLists (
      builtins.attrValues (builtins.mapAttrs (n: v: [ "--set-default" n v ]) noNvidiaEnv)
    );
  };
in
{
  environment.systemPackages = [ mpv ];
}
