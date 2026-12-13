{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  aws-lc,
  sqlite,
}:
rustPlatform.buildRustPackage rec {
  pname = "hcom";
  version = "0.7.31";

  src = fetchFromGitHub {
    owner = "aannoo";
    repo = "hcom";
    rev = "v${version}";
    hash = "sha256-l4BMGlNLYOG50fTabG6HpekR3hY6wAIbbikd34ZpIIY=";
  };

  cargoHash = "sha256-L7Cam0t/im/UfmgeedTu+QOHmq4BsaiW5EOhthkNRHw=";

  # Upstream's tests need a live terminal and an hcom environment; binary only.
  doCheck = false;

  # nixpkgs' cargo setup hook (cargoUseSystemLibs) makes aws-lc-sys (via
  # rustls) and libsqlite3-sys (rusqlite "bundled") link nixpkgs' aws-lc and
  # sqlite instead of building their vendored copies.
  nativeBuildInputs = [makeWrapper pkg-config];
  buildInputs = [aws-lc sqlite];

  # hcom must not update itself: the version changes only by bumping this pin
  # (design: one hcom version per live mailbox).
  postInstall = ''
    wrapProgram $out/bin/hcom --set HCOM_DISABLE_UPDATE 1
  '';

  meta = {
    description = "Lets coding agents message, watch and spawn each other across terminals";
    homepage = "https://github.com/aannoo/hcom";
    license = lib.licenses.mit;
    mainProgram = "hcom";
  };
}
