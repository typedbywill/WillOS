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
, release ? {}
}:

let
  pname = "betterkeepass";
  version = release.version or "0.1.0";

  debSrc = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/BetterKeePass_${version}_amd64.deb";
    sha256 = release.desktopSha256 or "842698f501ac895d09a70ab414c411e6694931c252331efc55d5a32631eced7c";
  };

  cliSrc = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/bkp-cli-${version}-x86_64-unknown-linux-gnu.tar.gz";
    sha256 = release.cliSha256 or "6c5b01145e099c3c3207070f1cc0528e08940583ef05c7b400f44e3def6a3706";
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
