{pkgs}: let
  inherit (pkgs.stdenv.hostPlatform) system;
  builds = {
    aarch64-darwin = ["darwin-aarch64" "f194c2c97c18cf3b1e55b5be86bcc6f31d8fb614e196da266986df44027e6e67"];
    x86_64-darwin = ["darwin-x64" "02fc11bf84ae4fc0ff8b63e744f4e25599a277109e144f65b0e2f491bc9e29d5"];
    aarch64-linux = ["linux-aarch64" "24f0230bcb70747cf48920197a22ba4e057d67636381a3a764b6a77f7062f159"];
    x86_64-linux = ["linux-x64" "a88270d43012c3dd0bf41f1977af753851c383b179c889ae1dba822c43533b8e"];
  };
  target = builtins.head builds.${system};
in
  pkgs.stdenvNoCC.mkDerivation rec {
    pname = "bun";
    version = "1.5.0";
    src = pkgs.fetchurl {
      url = "https://github.com/oven-sh/bun/releases/download/bun-v${version}/bun-${target}.zip";
      sha256 = builtins.elemAt builds.${system} 1;
    };
    nativeBuildInputs = [pkgs.unzip] ++ pkgs.lib.optional pkgs.stdenv.isLinux pkgs.autoPatchelfHook;
    buildInputs = pkgs.lib.optional pkgs.stdenv.isLinux pkgs.stdenv.cc.cc.lib;
    dontStrip = true;
    installPhase = ''
      install -Dm755 bun "$out/bin/bun"
      ln -s bun "$out/bin/bunx"
    '';
  }
