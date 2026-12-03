{ lib
, stdenv
, fetchurl
, dpkg
, autoPatchelfHook
, wrapGAppsHook3
, webkitgtk_4_1
, gtk3
, libsoup_3
, glib
, gdk-pixbuf
, cairo
, dbus
, openssl
, libayatana-appindicator
}:

let
  pname = "betterkeepass";
  version = "0.1.0";

  debSrc = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/BetterKeePass_${version}_amd64.deb";
    hash = "sha256-hCaY9QGsiV0Jpwq0FMQR5mlJMcJSMx78VdWjJjHs7Xw=";
  };

  cliSrc = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/bkp-cli-${version}-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-bFsBFF4JnDwyBwcPHMBSjgiUBYPvBce0APROPe9qNwY=";
  };
in
stdenv.mkDerivation {
  inherit pname version;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    webkitgtk_4_1
    gtk3
    libsoup_3
    glib
    gdk-pixbuf
    cairo
    dbus
    openssl
    libayatana-appindicator
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out
    tmpdir=$(mktemp -d)
    dpkg-deb -x ${debSrc} "$tmpdir"
    cp -r "$tmpdir/usr/." $out/
    rm -rf "$tmpdir"

    substituteInPlace $out/share/applications/BetterKeePass.desktop \
      --replace-fail 'Exec=betterkeepass-desktop' "Exec=$out/bin/betterkeepass-desktop"

    # Instalar bkp e bkp-proxy da release CLI
    clitmp=$(mktemp -d)
    tar -xzf ${cliSrc} -C "$clitmp"
    install -m 755 "$clitmp/bkp-cli-${version}-x86_64-unknown-linux-gnu/bkp" $out/bin/bkp
    install -m 755 "$clitmp/bkp-cli-${version}-x86_64-unknown-linux-gnu/bkp-proxy" $out/bin/bkp-proxy
    rm -rf "$clitmp"

    runHook postInstall
  '';

  meta = {
    description = "Sucessor open source do KeePassXC com passkeys e integração NixOS";
    homepage = "https://github.com/typedbywill/BetterKeePass";
    license = lib.licenses.gpl3Plus;
    mainProgram = "betterkeepass-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
