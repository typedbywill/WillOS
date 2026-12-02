{ lib
, appimageTools
, fetchurl
, stdenv
, webkitgtk_4_1
, gtk3
, libsoup_3
, openssl
, glib
, librsvg
, libayatana-appindicator
}:

let
  pname = "betterkeepass";
  version = "0.1.0";

  src = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/BetterKeePass_${version}_amd64.AppImage";
    hash = "sha256-shKAWJErXJXJulKF/QOPxCbDaCGTKKascGGHqke9LwE=";
  };

  cliSrc = fetchurl {
    url = "https://github.com/typedbywill/BetterKeePass/releases/download/v${version}/bkp-cli-${version}-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-bFsBFF4JnDwyBwcPHMBSjgiUBYPvBce0APROPe9qNwY=";
  };

  appimageContents = appimageTools.extract { inherit pname version src; };
  rpath = lib.makeLibraryPath [ stdenv.cc.cc.lib ];
in
appimageTools.wrapType2 {
  inherit pname version src;

  meta = {
    description = "Sucessor open source do KeePassXC com passkeys e integração NixOS";
    homepage = "https://github.com/typedbywill/BetterKeePass";
    license = lib.licenses.gpl3Plus;
    mainProgram = "betterkeepass-desktop";
    platforms = [ "x86_64-linux" ];
  };

  extraPkgs = _: [
    webkitgtk_4_1
    gtk3
    libsoup_3
    openssl
    glib
    librsvg
    libayatana-appindicator
  ];

  extraInstallCommands = ''
    mkdir -p $out/share/icons
    cp -r ${appimageContents}/usr/share/icons/hicolor $out/share/icons/

    install -m 444 -D ${appimageContents}/BetterKeePass.desktop \
      -t $out/share/applications

    mv $out/bin/betterkeepass $out/bin/betterkeepass-desktop

    substituteInPlace $out/share/applications/BetterKeePass.desktop \
      --replace-fail 'Exec=betterkeepass-desktop' "Exec=$out/bin/betterkeepass-desktop"

    # Instalar bkp e bkp-proxy da release CLI
    tmpdir=$(mktemp -d)
    tar -xzf ${cliSrc} -C "$tmpdir"
    install -m 755 "$tmpdir/bkp-cli-${version}-x86_64-unknown-linux-gnu/bkp" $out/bin/bkp
    install -m 755 "$tmpdir/bkp-cli-${version}-x86_64-unknown-linux-gnu/bkp-proxy" $out/bin/bkp-proxy
    rm -rf "$tmpdir"

    for bin in $out/bin/bkp $out/bin/bkp-proxy; do
      patchelf \
        --set-interpreter "${stdenv.cc.bintools.dynamicLinker}" \
        --set-rpath "${rpath}" \
        "$bin"
    done
  '';
}
