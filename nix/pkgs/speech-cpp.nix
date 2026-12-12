# speech.cpp official release archive (https://github.com/nyosegawa/speech.cpp).
# Pin the release archive here; `speech update` writes ~/.local/bin/speech and
# would shadow this derivation. Downloaded models live under
# ~/Library/Caches/speech.cpp (macOS) / ~/.cache/speech.cpp (Linux) and stay
# unmanaged.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  autoPatchelfHook,
}: let
  version = "0.15.0";
  targets = {
    aarch64-darwin = {
      platform = "macos-arm64-metal";
      hash = "sha256-frTayFyi5plFR/NDa0JfloyWVV6QfKM84WddIyziwU8=";
    };
    x86_64-linux = {
      platform = "linux-x64-cpu";
      hash = "sha256-AJFOULjkZWQi42GHlc5pT3vkzilAIyzgK0/APQ2Lp84=";
    };
  };
  target =
    targets.${stdenvNoCC.hostPlatform.system}
    or (throw "speech-cpp is unsupported on ${stdenvNoCC.hostPlatform.system}");
in
  stdenvNoCC.mkDerivation {
    pname = "speech-cpp";
    inherit version;

    src = fetchurl {
      url = "https://github.com/nyosegawa/speech.cpp/releases/download/v${version}/speech-${version}-${target.platform}.zip";
      inherit (target) hash;
    };

    nativeBuildInputs =
      [unzip]
      ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [autoPatchelfHook];

    unpackPhase = ''
      runHook preUnpack
      mkdir source
      unzip -q "$src" -d source
      cd source
      runHook postUnpack
    '';

    dontConfigure = true;
    dontBuild = true;
    # Preserve the release binary signature on macOS.
    dontFixup = stdenvNoCC.hostPlatform.isDarwin;

    installPhase = ''
      runHook preInstall
      install -Dm755 speech "$out/bin/speech"
      install -Dm644 speech.h "$out/include/speech.h"
      mkdir -p "$out/lib"
      cp -P libspeech* "$out/lib/"
      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      "$out/bin/speech" --version | grep -F "speech.cpp ${version},"
      runHook postInstallCheck
    '';

    meta = {
      description = "Speech synthesis, recognition, VAD, and diarization in C++ on ggml";
      homepage = "https://github.com/nyosegawa/speech.cpp";
      license = lib.licenses.mit;
      mainProgram = "speech";
      platforms = builtins.attrNames targets;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  }
