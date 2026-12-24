{ lib, stdenv, buildNpmPackage, nodejs, makeWrapper, autoPatchelfHook, zlib }:

# Remotion publishes no standalone CLI, only npm packages, so this installs
# @remotion/cli and create-video from the lockfile next to this file.
#
# To update: bump the versions in package.json, run
#   npm install --package-lock-only --ignore-scripts
# here, then refresh npmDepsHash with `prefetch-npm-deps package-lock.json`.
buildNpmPackage {
  pname = "remotion";
  version = (lib.importJSON ./package.json).version;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [ ./package.json ./package-lock.json ];
  };

  npmDepsHash = "sha256-aIuPfbs9NuEMPeunWCnxI7OhJs0axn/qpca4HiELUZU=";

  # esbuild's postinstall is only an optimisation; nothing here needs scripts.
  npmRebuildFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;

  # The compositor (with its bundled ffmpeg) and rspack ship as glibc ELFs.
  nativeBuildInputs = [ makeWrapper autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib zlib ];
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/remotion
    cp -r node_modules package.json $out/lib/remotion/

    makeWrapper ${lib.getExe nodejs} $out/bin/remotion \
      --add-flags $out/lib/remotion/node_modules/@remotion/cli/remotion-cli.js
    makeWrapper ${lib.getExe nodejs} $out/bin/create-video \
      --add-flags $out/lib/remotion/node_modules/create-video/bin.js

    runHook postInstall
  '';

  meta = with lib; {
    description = "Make videos programmatically with React";
    homepage = "https://github.com/remotion-dev/remotion";
    # Source-available: free for individuals and small companies only.
    license = licenses.unfree;
    sourceProvenance = with sourceTypes; [ fromSource binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "remotion";
  };
}
