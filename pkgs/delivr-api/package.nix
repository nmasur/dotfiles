{
  lib,
  stdenvNoCC,
  bun,
  fetchFromGitHub,
  makeBinaryWrapper,
  writableTmpDirAsHomeHook,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "delivr-api";
  version = "1.0.5";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "Delivr-Project";
    repo = "Delivr-API";
    tag = "v${finalAttrs.version}";
    hash = "sha256-EWDYb17s3Vl93iiS7Iu9FyYCzVerJN8cUsyT3ASmm6w=";
  };

  node_modules = stdenvNoCC.mkDerivation {
    pname = "${finalAttrs.pname}-node_modules";
    inherit (finalAttrs) version src;

    __structuredAttrs = true;
    strictDeps = true;

    impureEnvVars = lib.fetchers.proxyImpureEnvVars ++ [
      "GIT_PROXY_COMMAND"
      "SOCKS_SERVER"
    ];

    nativeBuildInputs = [
      bun
      writableTmpDirAsHomeHook
    ];

    dontConfigure = true;

    buildPhase = ''
      runHook preBuild

      export BUN_INSTALL_CACHE_DIR=$(mktemp -d)
      bun install \
        --production \
        --cpu="*" \
        --os="*" \
        --libc="*" \
        --frozen-lockfile \
        --ignore-scripts \
        --no-progress

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -R ./node_modules $out/node_modules
      find $out -type f -name '*.exe' -delete

      runHook postInstall
    '';

    dontFixup = true;

    outputHash = "sha256-q1C7lqHj5BVlDDsc4bnGOSLlq+5TaOyHazI5qGBCMIo=";
    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
  };

  nativeBuildInputs = [
    bun
    makeBinaryWrapper
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/delivr-api $out/bin
    cp -R src scripts drizzle package.json tsconfig.json tsconfig $out/lib/delivr-api/
    cp -R ${finalAttrs.node_modules}/node_modules $out/lib/delivr-api/node_modules

    makeBinaryWrapper ${lib.getExe bun} $out/bin/delivr-api \
      --add-flags "run $out/lib/delivr-api/scripts/entrypoint.ts" \
      --set-default NODE_ENV "production" \
      --set-default DLA_DB_MIGRATION_DIR "$out/lib/delivr-api/drizzle/migrations/sqlite"

    runHook postInstall
  '';

  meta = {
    description = "Self-hostable webmail backend built on Bun and Hono";
    homepage = "https://github.com/Delivr-Project/Delivr-API";
    license = lib.licenses.agpl3Only;
    mainProgram = "delivr-api";
    platforms = bun.meta.platforms;
  };
})
