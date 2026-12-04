# Selawik: fonte open-source da Microsoft (OFL), substituta métrica do Segoe UI.
{ lib, stdenvNoCC, fetchzip }:

stdenvNoCC.mkDerivation rec {
  pname = "selawik";
  version = "1.01";

  src = fetchzip {
    url = "https://github.com/microsoft/Selawik/releases/download/${version}/Selawik_Release.zip";
    hash = "sha256-BbjXJ8HFXrRklMOnGXyZIZeQ5Oksda4AqQXHmNqN6AQ=";
    stripRoot = false;
  };

  installPhase = ''
    runHook preInstall
    install -Dm644 -t $out/share/fonts/truetype *.ttf
    runHook postInstall
  '';

  meta = {
    description = "Microsoft's open-source fallback font for Segoe UI";
    homepage = "https://github.com/microsoft/Selawik";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
