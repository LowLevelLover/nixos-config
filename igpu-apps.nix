{ lib, pkgs-stable, ... }:

# GTK4 apps render through Vulkan (or EGL) and probe every ICD/vendor at
# startup; NVIDIA's opens /dev/nvidia* and wakes the dGPU out of RTD3 for as
# long as the window is open (pavucontrol and satty both did, ~1s after launch).
# Pin them to Mesa/Intel. symlinkJoin + wrapProgram only adds a wrapper, so the
# cached builds are kept; --set-default leaves room to override by hand.
let
  noNvidiaEnv = import ./no-nvidia-env.nix;

  igpuOnly = pkg: pkgs-stable.symlinkJoin {
    name = "${pkg.name}-igpu";
    paths = [ pkg ];
    nativeBuildInputs = [ pkgs-stable.makeWrapper ];
    postBuild = ''
      for f in $out/bin/*; do
        wrapProgram "$f" ${lib.concatStringsSep " " (lib.mapAttrsToList (n: v: "--set-default ${n} ${v}") noNvidiaEnv)}
      done
    '';
    inherit (pkg) meta;
  };
in
{
  environment.systemPackages = map igpuOnly (with pkgs-stable; [
    pavucontrol # volume mixer
    satty # screenshot annotation (ScreenShot.sh --satty)
  ]);
}
