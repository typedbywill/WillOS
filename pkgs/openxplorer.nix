# OpenXplorer: gerenciador de arquivos que recria o Explorer do Windows 11 (Rust + GTK 4).
# https://github.com/AKolenda/openxplorer — AGPL-3.0-only
{ lib, stdenv, rustPlatform, fetchFromGitHub, pkg-config, wrapGAppsHook4, python3
, glib, gtk4, pango, graphene, sqlite, libsoup_3, gst_all_1, hicolor-icon-theme
, desktop-file-utils }:

rustPlatform.buildRustPackage rec {
  pname = "openxplorer";
  version = "2.0.29";

  src = fetchFromGitHub {
    owner = "AKolenda";
    repo = "openxplorer";
    rev = "v${version}";
    hash = "sha256-FKkNsZHojNITnIQCzsarTnTM+8+aw3iSkMuvbhQKv2g=";
  };

  cargoRoot = "native";
  buildAndTestSubdir = "native";
  cargoHash = "sha256-rBJSepf5EskseEdYUNaJIEx37VPjfVIDa0anFGC7Qu8=";

  # Canal estável (o mesmo dos pacotes .deb/.rpm oficiais)
  env.OX_APP_ID = "io.winspace.Development";

  cargoBuildFlags = [
    "--package" "ox-app" "--bin" "openxplorer-native"
    "--package" "ox-core" "--bin" "openxplorer-mount-share"
    "--package" "ox-core" "--bin" "openxplorer-admin-delete"
  ];
  doCheck = false;

  nativeBuildInputs = [ pkg-config wrapGAppsHook4 python3 glib desktop-file-utils ];
  buildInputs = [
    glib gtk4 pango graphene sqlite libsoup_3 hicolor-icon-theme
    gst_all_1.gstreamer gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good
  ];

  # Usa o script de instalação do próprio projeto (layout FHS em /usr) e
  # depois move tudo para $out, corrigindo os caminhos absolutos.
  installPhase = ''
    runHook preInstall
    set -x
    rel=target/${stdenv.hostPlatform.rust.cargoShortTarget}/release
    [ -d "$rel" ] || rel=native/target/${stdenv.hostPlatform.rust.cargoShortTarget}/release
    [ -d "$rel" ] || rel=$(dirname $(find . -type f -name openxplorer-native -perm -u+x | head -1))
    python3 native/tools/package_data.py --app-id "$OX_APP_ID" --layout fhs \
      --program "$rel/openxplorer-native" \
      --mount-helper "$rel/openxplorer-mount-share" \
      --admin-delete "$rel/openxplorer-admin-delete" \
      --destdir "$TMPDIR/stage"
    mkdir -p $out
    cp -a "$TMPDIR/stage/usr/." $out/
    if [ -d "$TMPDIR/stage/etc" ]; then cp -a "$TMPDIR/stage/etc" $out/; fi
    for f in $( (grep -rlI '/usr/' $out || true) | grep -v '/share/licenses/' ); do
      substituteInPlace "$f" \
        --replace-quiet /usr/bin/ $out/bin/ \
        --replace-quiet /usr/libexec/ $out/libexec/ \
        --replace-quiet /usr/share/ $out/share/
    done
    runHook postInstall
  '';

  meta = {
    description = "Windows 11 File Explorer-style file manager for Linux";
    homepage = "https://openxplorer.app";
    license = lib.licenses.agpl3Only;
    platforms = lib.platforms.linux;
    mainProgram = "openxplorer";
  };
}
