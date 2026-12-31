{
  pkgs,
  inputs,
  system,
  enableLlmAgents ? pkgs.stdenv.isDarwin,
}:
with pkgs; let
  inherit (stdenv) isDarwin;
  llmAgentsPkgs = inputs.llm-agents-nix.packages.${system};
  # Miniflare explicitly supports this runtime-path override. Keep its
  # verifier current even when a CLI pins an older Miniflare/workerd pair.
  workerdSecurity = callPackage ./pkgs/workerd-security.nix {};
  # Local search backend for Pi (K-373): SearXNG-compatible, loopback only.
  rustxng = callPackage ./pkgs/rustxng.nix {};
  securityRustPlatform =
    (import inputs.nixpkgs-build {
      inherit system;
      config.allowUnfree = true;
    }).rustPlatform;
  agentBrowser = (llmAgentsPkgs.agent-browser.override {rustPlatform = securityRustPlatform;}).overrideAttrs (attrs: old: {
    patches = (old.patches or []) ++ [./pkgs/agent-browser/tls-dependencies.patch];
    cargoDeps = securityRustPlatform.fetchCargoVendor {
      inherit (attrs) src patches;
      sourceRoot = "source/cli";
      name = "agent-browser-${attrs.version}";
      hash = "sha256-ghreYhTRO+M7cmbEFOozbyyX833LKvBHdXhmTycHALk=";
    };
  });
  # The source-built package lacks the manifest/helpers required by the
  # default daemon startup since 0.157. Keep the official macOS bundle intact.
  codexCli =
    if isDarwin
    then
      stdenvNoCC.mkDerivation rec {
        pname = "codex";
        version = "0.177.3";
        src = fetchurl {
          url = "https://github.com/openai/codex/releases/download/rust-v${version}/codex-package-${stdenv.hostPlatform.rust.rustcTarget}.tar.gz";
          sha256 =
            {
              aarch64-darwin = "sha256-XNf8R1K3+QQ/y78Abr47xzPHFx7lzb8Rb9Q98ZSblzY=";
              x86_64-darwin = "sha256-QNtRlZX+OO0ZMCnLsA1JI01hL0pmHLU+ZnjbbU6To4k=";
            }.${
              system
            };
        };
        unpackPhase = ''
          runHook preUnpack
          mkdir source
          tar -xzf $src -C source
          cd source
          runHook postUnpack
        '';
        dontConfigure = true;
        dontBuild = true;
        dontFixup = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/libexec/codex $out/bin
          cp -R . $out/libexec/codex/
          ln -s ../libexec/codex/bin/codex $out/bin/codex
          runHook postInstall
        '';
        doInstallCheck = true;
        installCheckPhase = ''
          runHook preInstallCheck
          test -f $out/libexec/codex/codex-package.json
          test -x $out/libexec/codex/bin/codex-code-mode-host
          test -x $out/libexec/codex/codex-path/rg
          $out/bin/codex --version | grep -F "codex-cli ${version}"
          runHook postInstallCheck
        '';
        meta =
          llmAgentsPkgs.codex.meta
          // {
            sourceProvenance = [lib.sourceTypes.binaryNativeCode];
            platforms = lib.platforms.darwin;
          };
      }
    else llmAgentsPkgs.codex;
  devinPkgs = import inputs.nixpkgs-devin {
    inherit system;
    config.allowUnfree = true;
  };
  devinCli = devinPkgs.stdenvNoCC.mkDerivation rec {
    pname = "devin-cli";
    version = "3000.11.92";

    src = fetchurl (
      if system == "aarch64-darwin"
      then {
        url = "https://static.devin.ai/cli/${version}/devin-${version}-aarch64-apple-darwin.tar.gz";
        hash = "sha256-YEc5IhLOBz7eJyTYQkbMBN1HgRodHiCE7uclJwOUCsE=";
      }
      else if system == "x86_64-darwin"
      then {
        url = "https://static.devin.ai/cli/${version}/devin-${version}-x86_64-apple-darwin.tar.gz";
        hash = "sha256-Wc9FdvCzRfidskj5moJWLS7XoYn3zioyc/tTdKdJ56w=";
      }
      else if system == "aarch64-linux"
      then {
        url = "https://static.devin.ai/cli/${version}/devin-${version}-aarch64-unknown-linux.tar.gz";
        hash = "sha256-iB6DsN8G3VejBwBOKZQHwsN0XyiFRuCjOaZ/vr58tsA=";
      }
      else if system == "x86_64-linux"
      then {
        url = "https://static.devin.ai/cli/${version}/devin-${version}-x86_64-unknown-linux.tar.gz";
        hash = "sha256-LYKROWguA4zxIlEPEXDu49cGC8x+v5JEXLxdKMn7z6A=";
      }
      else throw "devin-cli is unsupported on ${system}"
    );

    sourceRoot = ".";
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/devin "$out/bin/devin"
      if [ -d share ]; then
        cp -R share "$out/share"
      fi
      runHook postInstall
    '';

    meta = {
      description = "Devin CLI";
      homepage = "https://docs.devin.ai/work-with-devin/devin-cli";
      license = lib.licenses.unfree;
      mainProgram = "devin";
      platforms = ["aarch64-darwin" "x86_64-darwin" "aarch64-linux" "x86_64-linux"];
    };
  };
  # Cloudflare's unified CLI (technical preview,
  # https://blog.cloudflare.com/cf-cli-local-explorer/). Not yet in nixpkgs,
  # so wrap the published npm tarball. The tarball ships a prebuilt dist/
  # but its devDependencies reference an unpublished vendor tarball, so they
  # are stripped and a prod-only lockfile is committed at
  # nix/pkgs/cf/pnpm-lock.yaml. fetchPnpmDeps is unusable: a dependency ships
  # a non-JSON .json file that breaks the fetcher's jq pass, so node_modules
  # is materialized by a fixed-output derivation instead. Bump: update
  # version + both hashes, then regenerate the lockfile from the unpacked
  # tarball after deleting devDependencies
  # (`pnpm install --lockfile-only --ignore-scripts`).
  cfCli = let
    version = "1.0.0-beta.20";
    src =
      runCommand "cf-${version}-src" {
        tarball = fetchurl {
          url = "https://registry.npmjs.org/cf/-/cf-${version}.tgz";
          hash = "sha256-ITv9lUJXSut0qeOU2cfXkxq1dFxJQorMj18bqLUlMzE=";
        };
        nativeBuildInputs = [jq];
      } ''
        mkdir $out
        tar -xzf "$tarball" -C $out --strip-components=1
        chmod -R u+w $out
        jq 'del(.devDependencies)' $out/package.json > $out/package.json.new
        mv $out/package.json.new $out/package.json
        cp ${./pkgs/cf/pnpm-lock.yaml} $out/pnpm-lock.yaml
      '';
    nodeModules = stdenvNoCC.mkDerivation {
      name = "cf-${version}-node-modules";
      inherit src;
      nativeBuildInputs = [
        cacert
        nodejs
        pnpm
        writableTmpDirAsHomeHook
      ];
      outputHash = "sha256-JCGfqY22//SrWa1WhO+sbgtSJfdNIWUArSjlYJjRJbA=";
      outputHashAlgo = "sha256";
      outputHashMode = "recursive";
      # Skip fixup: patchShebangs would rewrite script shebangs to store
      # paths, which fixed-output derivations may not reference.
      dontFixup = true;
      installPhase = ''
        runHook preInstall
        export pnpm_config_pm_on_fail=ignore
        export pnpm_config_side_effects_cache=false
        export pnpm_config_update_notifier=false
        pnpm config set reporter append-only
        pnpm config set store-dir "$TMPDIR/pnpm-store"
        pnpm install --frozen-lockfile --ignore-scripts --prod
        # Normalize files embedding the build dir or timestamps so the
        # fixed-output hash is reproducible.
        rm -f node_modules/.modules.yaml node_modules/.pnpm-workspace-state-v1.json
        find node_modules \( -name '*.cmd' -o -name '*.ps1' \) -delete
        find node_modules -path '*/.bin/*' -type f -exec sed -i "s|$PWD|__PNPM_ROOT__|g" {} +
        mkdir $out
        cp -r node_modules $out/node_modules
        runHook postInstall
      '';
    };
  in
    stdenvNoCC.mkDerivation {
      pname = "cf";
      inherit version src;

      nativeBuildInputs = [
        makeWrapper
        nodejs
      ];

      dontConfigure = true;
      dontBuild = true;

      installPhase = ''
        runHook preInstall
        mkdir -p $out/lib/node_modules/cf
        cp -r bin dist package.json $out/lib/node_modules/cf/
        cp -r ${nodeModules}/node_modules $out/lib/node_modules/cf/node_modules
        makeWrapper ${lib.getExe nodejs} $out/bin/cf \
          --set MINIFLARE_WORKERD_PATH ${lib.getExe workerdSecurity} \
          --add-flags "$out/lib/node_modules/cf/bin/cf"
        ln -s cf $out/bin/cloudflare
        runHook postInstall
      '';

      meta = {
        description = "Cloudflare CLI - manage Cloudflare resources (technical preview)";
        homepage = "https://github.com/cloudflare/cf";
        license = lib.licenses.mit;
        mainProgram = "cf";
      };
    };
  # macism is unchanged; reuse its installed Swift toolchain instead of rebuilding Swift.
  macismCliOnly = devinPkgs.macism.overrideAttrs (oldAttrs: {
    postInstall =
      (oldAttrs.postInstall or "")
      + ''
        rm -rf "$out/Applications"
      '';
  });
in
  [
    awscli2
    alejandra
    antigravity-cli
    bws
    (import ./bun.nix {inherit pkgs;})
    cmake
    curl
    deadnix
    devinCli
    fd
    gh
    gitleaks
    google-cloud-sdk
    jq
    just
    nodejs_24
    openssl
    pkg-config
    pnpm
    python313
    ripgrep
    rustxng
    shellcheck
    shfmt
    (callPackage ./pkgs/speech-cpp.nix {})
    statix
    rustup
    unzip
    uv
    yq-go
    zstd
  ]
  ++ lib.optionals (!isDarwin) [
    kiro-cli
    obsidian
    slack
  ]
  ++ lib.optionals enableLlmAgents [
    agentBrowser
    codexCli
    llmAgentsPkgs.opencode
    (llmAgentsPkgs.pi.override {inherit bun;})
  ]
  ++ lib.optionals (enableLlmAgents && system == "aarch64-darwin") [
    (callPackage ./pkgs/obscura.nix {})
  ]
  ++ lib.optionals (system == "aarch64-darwin") [
    (callPackage ./pkgs/agent-desktop.nix {})
  ]
  ++ lib.optionals isDarwin [
    # The node_modules FOD hash below is platform-specific (pnpm installs
    # optional deps for the build platform only). To support Linux, build
    # the FOD there and pick the hash per system.
    cfCli
    macismCliOnly
    (stdenvNoCC.mkDerivation rec {
      pname = "sakanacode";
      version = "0.2.1";
      src = fetchurl {
        url = "https://dl.code.sakana.ai/cli/v1/darwin-aarch64/${version}/sakana.tar.gz";
        hash = "sha256-dAdnGSK+/UIePo6FBvjriOnmn6k8TGiJoGoZ3pf8WfM=";
      };
      sourceRoot = ".";
      dontFixup = true;
      installPhase = "install -Dm755 sakana $out/bin/sakana";
    })
  ]
