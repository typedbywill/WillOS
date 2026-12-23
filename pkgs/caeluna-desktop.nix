{ lib
, appimageTools
, fetchurl
, release ? {}
}:

let
  pname = "caeluna-desktop";
  version = release.version or "0.1.0";
  src = fetchurl {
    url = "https://caeluna.org/downloads/Caeluna-Desktop_${version}_amd64.AppImage";
    sha256 = release.sha256 or "106ec36f06b1f3e007da2fe9b713eeeaae22626d619fbb284752cb52f4dec942";
  };
  appimageContents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    install -Dm444 "${appimageContents}/Caeluna Desktop.desktop" \
      "$out/share/applications/caeluna-desktop.desktop"
    substituteInPlace "$out/share/applications/caeluna-desktop.desktop" \
      --replace-fail 'Exec=caeluna' 'Exec=caeluna-desktop'
    mkdir -p "$out/share/icons"
    cp -r "${appimageContents}/usr/share/icons/hicolor" "$out/share/icons/"
  '';

  meta = {
    description = "Text and file transfer between your computer and Caeluna Launcher";
    homepage = "https://caeluna.org";
    license = lib.licenses.unfree;
    mainProgram = "caeluna-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
