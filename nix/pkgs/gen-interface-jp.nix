{
  fetchurl,
  lib,
  stdenvNoCC,
  unzip,
}:
stdenvNoCC.mkDerivation rec {
  pname = "gen-interface-jp";
  version = "0.8.1";

  src = fetchurl {
    url = "https://github.com/yamatoiizuka/gen-interface-jp/releases/download/v${version}/GenInterfaceJP-${version}.zip";
    hash = "sha256-u1xg2kw/nNqd08tQHy2k6oKhidWQj916qH8+gIq7uuQ=";
  };

  nativeBuildInputs = [unzip];

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -d "$out/share/fonts/truetype" "$out/share/licenses/gen-interface-jp"
    install -m 644 "Gen Interface JP"/*.ttf "$out/share/fonts/truetype/"
    install -m 644 "Gen Interface JP Display"/*.ttf "$out/share/fonts/truetype/"
    install -m 644 OFL.txt "$out/share/licenses/gen-interface-jp/OFL.txt"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test "$(find "$out/share/fonts/truetype" -maxdepth 1 -name '*.ttf' | wc -l)" -eq 16
    runHook postInstallCheck
  '';

  meta = {
    description = "Japanese and Latin UI font blending Inter with Noto Sans JP";
    homepage = "https://gen.typesetting.jp/";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
