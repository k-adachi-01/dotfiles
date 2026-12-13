{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
}: let
  version = "2.0.21";
  # Official sidecars: https://x.ai/cli/unified/agent-host-<version>-<slug>.sha256
  # The legacy 1.0 feed (llm-agents.nix#grok) is a different binary.
  sources = {
    aarch64-darwin = {
      slug = "macos-aarch64";
      hash = "sha256-xPkGiWlknysWJT79I3NI2T803QbU9CNCLnVvFJqGYuk=";
    };
    x86_64-darwin = {
      slug = "macos-x86_64";
      hash = "sha256-5Ww7eitR2Py/hYANWl2W0lVxj/Luq8u1i0guZD9iIAo=";
    };
    aarch64-linux = {
      slug = "linux-aarch64";
      hash = "sha256-jy8Ib/pwf3eA+GM/DvJSV9lj5B81OnaKDweXCRgNyCU=";
    };
    x86_64-linux = {
      slug = "linux-x86_64";
      hash = "sha256-wuHg6bL9xz4iynULc5Zh6TfyNa5YE90sRUnDUPVbwIo=";
    };
  };
  source =
    sources.${stdenvNoCC.hostPlatform.system}
    or (throw "Grok Build unified has no binary for ${stdenvNoCC.hostPlatform.system}");
in
  stdenvNoCC.mkDerivation {
    pname = "grok";
    inherit version;

    src = fetchurl {
      url = "https://x.ai/cli/unified/agent-host-${version}-${source.slug}";
      inherit (source) hash;
    };

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    # Static, signed binary. Fixup would rewrite a signature that still verifies.
    dontFixup = true;

    nativeBuildInputs = [makeWrapper];

    installPhase = ''
      runHook preInstall
      install -Dm755 $src $out/libexec/grok/agent-host
      install -d $out/bin
      # Same command names as the unified installer. The store path is immutable,
      # so the updater stays off and the channel pin keeps `grok update` on unified.
      for name in grok agent gork agent-host; do
        makeWrapper $out/libexec/grok/agent-host $out/bin/$name \
          --argv0 $name \
          --set GROK_DISABLE_AUTOUPDATER 1 \
          --set GROK_UPDATE_CHANNEL unified
      done
      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      export HOME=$(mktemp -d)
      versionOutput="$($out/bin/grok --version)"
      echo "$versionOutput"
      echo "$versionOutput" | grep -F "${version}"
      runHook postInstallCheck
    '';

    meta = {
      description = "Grok Build unified CLI";
      homepage = "https://grok.com/product/build";
      license = lib.licenses.unfree;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "grok";
      platforms = builtins.attrNames sources;
    };
  }
