{ stdenvNoCC, fetchurl, lib, autoPatchelfHook, versionCheckHook }:

stdenvNoCC.mkDerivation rec {
  pname = "antigravity-cli";
  version = "1.5.19";

  # Release tags have no "v" prefix.
  src = fetchurl {
    url = "https://github.com/google-antigravity/antigravity-cli/releases/download/${version}/agy_cli_linux_x64.tar.gz";
    hash = "sha256-lxpKpwf7CIbU4d9fH1C617AapJLQsfE99Op0AultrpA=";
  };

  # The archive is a single Go ELF (`antigravity`) that only links glibc;
  # autoPatchelf just fixes its interpreter for NixOS.
  nativeBuildInputs = [ autoPatchelfHook ];

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    # Same command name as the nixpkgs package.
    install -Dm755 antigravity $out/bin/agy

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = with lib; {
    description = "Google's Go-based terminal user interface (TUI) agent client";
    homepage = "https://github.com/google-antigravity/antigravity-cli";
    license = licenses.unfree;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "agy";
  };
}
