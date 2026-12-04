# Tema de ícones "Win11" (yeyushengfan258): recriação livre do visual do Windows 11
# (pastas amarelas etc.). Usado pelo Dolphin para a experiência estilo Explorer.
{ lib, stdenvNoCC, fetchFromGitHub, gtk3, hicolor-icon-theme }:

stdenvNoCC.mkDerivation {
  pname = "win11-icon-theme";
  version = "unstable-2025";

  src = fetchFromGitHub {
    owner = "yeyushengfan258";
    repo = "Win11-icon-theme";
    rev = "a5b460a407da143b32f19a503d7fcebb3edf2371";
    hash = "sha256-+GtOkOVSWlNTdKSs0R86LhnpbBZ21Y0ML3V8pwDUUSc=";
  };

  nativeBuildInputs = [ gtk3 ];
  propagatedBuildInputs = [ hicolor-icon-theme ];

  dontBuild = true;
  dontDropIconThemeCache = true;
  dontPatchELF = true;
  dontRewriteSymlinks = true;

  installPhase = ''
    runHook preInstall
    patchShebangs install.sh
    mkdir -p $out/share/icons
    ./install.sh -d $out/share/icons -n Win11
    # O repositório tem links apontando para variantes de cor não instaladas
    find $out -xtype l -delete
    runHook postInstall
  '';

  meta = {
    description = "Icon theme inspired by Windows 11";
    homepage = "https://github.com/yeyushengfan258/Win11-icon-theme";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
}
