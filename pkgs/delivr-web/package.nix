{
  lib,
  stdenv,
  bun,
  nodejs,
  fetchFromGitHub,
  makeBinaryWrapper,
  writableTmpDirAsHomeHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "delivr-web";
  version = "1.0.7";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "Delivr-Project";
    repo = "Delivr-Web";
    tag = "v${finalAttrs.version}";
    hash = "sha256-vdxt34bKZRZ6iMg1/Y1AdZVsVI8UIe2FYghZ4JxepPw=";
  };

  node_modules = stdenv.mkDerivation {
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

    outputHash = "sha256-Hwk8ZBmX+LCeazX+3sjnCMQUcpyAP4okNWzQQBMXhTw=";
    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
  };

  nativeBuildInputs = [
    bun
    nodejs
    makeBinaryWrapper
    writableTmpDirAsHomeHook
  ];

  env = {
    NUXT_TELEMETRY_DISABLED = "1";
    CI = "1";
  };

  postPatch = ''
    # Allow usernames as short as 1 character (upstream requires at least 5)
    substituteInPlace app/api-client/zod.gen.ts \
      --replace-fail 'z.string().min(5).max(40).regex(/^(?!.*[.-]{2})(?!.*--)(?!.*\.\.)[a-z0-9](?:[a-z0-9._-]{3,38}[a-z0-9_])?$/)' 'z.string().min(1).max(40).regex(/^(?!.*[.-]{2})(?!.*--)(?!.*\.\.)[a-z0-9](?:[a-z0-9._-]{0,38}[a-z0-9_])?$/)'
    substituteInPlace "app/pages/(app)/settings/index.vue" \
      --replace-fail ".min(5, 'Must be at least 5 characters')" ".min(1, 'Must be at least 1 character')"
    substituteInPlace app/pages/auth/signup.vue \
      --replace-fail '.min(5, "Must be at least 5 characters")' '.min(1, "Must be at least 1 character")'
  '';

  configurePhase = ''
    runHook preConfigure

    cp -R ${finalAttrs.node_modules}/node_modules ./node_modules
    chmod -R u+w ./node_modules
    patchShebangs --build ./node_modules

    runHook postConfigure
  '';

  buildPhase = ''
    runHook preBuild

    bun run postinstall
    bun run build

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/delivr-web $out/bin
    cp -R .output $out/lib/delivr-web/.output

    makeBinaryWrapper ${lib.getExe bun} $out/bin/delivr-web \
      --add-flags "run $out/lib/delivr-web/.output/server/index.mjs" \
      --set-default NITRO_ENV "production" \
      --set-default NITRO_HOST "127.0.0.1" \
      --set-default NITRO_PORT "14128"

    runHook postInstall
  '';

  meta = {
    description = "Self-hostable webmail client and PWA built with Nuxt 4";
    homepage = "https://github.com/Delivr-Project/Delivr-Web";
    license = lib.licenses.agpl3Only;
    mainProgram = "delivr-web";
    platforms = bun.meta.platforms;
  };
})
