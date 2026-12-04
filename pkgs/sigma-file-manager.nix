# Sigma File Manager: gerenciador de arquivos moderno e open source (AppImage oficial).
# https://github.com/aleksey-hoffman/sigma-file-manager
{ lib, appimageTools, fetchurl }:

let
  pname = "sigma-file-manager";
  version = "2.3.0";
  src = fetchurl {
    url = "https://github.com/aleksey-hoffman/sigma-file-manager/releases/download/v${version}/Sigma-File-Manager-${version}-linux.AppImage";
    hash = "sha256-h8RsK8qGDa/vZnenVRvZVpCiK/mZJRwy8aLjZo7If8c=";
  };
  contents = appimageTools.extractType2 { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    desktop=$(find ${contents} -maxdepth 1 -name '*.desktop' | head -1)
    if [ -n "$desktop" ]; then
      install -Dm644 "$desktop" $out/share/applications/${pname}.desktop
      sed -i "s|^Exec=[^ ]*|Exec=${pname}|" $out/share/applications/${pname}.desktop
    fi
    if [ -d ${contents}/usr/share/icons ]; then
      cp -r ${contents}/usr/share/icons $out/share/
    fi
  '';

  meta = {
    description = "Modern open-source file manager";
    homepage = "https://github.com/aleksey-hoffman/sigma-file-manager";
    license = lib.licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  };
}
