{
  fetchurl,
  lib,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation rec {
  pname = "obscura";
  version = "0.2.9";

  src = fetchurl {
    url = "https://github.com/h4ckf0r0day/obscura/releases/download/v${version}/obscura-aarch64-macos.tar.gz";
    hash = "sha256-Sz28kybJNZVMbn9/EZ1eCRm36chkfnE/QVuHvQNoE8o=";
  };

  sourceRoot = ".";
  dontBuild = true;
  # Retain the Mach-O code signatures of the upstream release.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -d "$out/bin"
    install -m 755 obscura obscura-worker "$out/bin/"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test "$("$out/bin/obscura" --version)" = "obscura ${version}"
    test -x "$out/bin/obscura-worker"
    runHook postInstallCheck
  '';

  meta = {
    description = "Headless browser with native rendering and MCP support";
    homepage = "https://obscura.sh";
    license = lib.licenses.asl20;
    mainProgram = "obscura";
    platforms = ["aarch64-darwin"];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
  };
}
