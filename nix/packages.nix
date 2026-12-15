{
  pkgs,
  inputs,
  system,
  enableLlmAgents ? pkgs.stdenv.isDarwin,
  enableSourceBuiltTools ? pkgs.stdenv.isDarwin,
}:
with pkgs; let
  inherit (stdenv) isDarwin;
  llmAgentsPkgs = inputs.llm-agents-nix.packages.${system};
  # Miniflare explicitly supports this runtime-path override. Keep its
  # verifier current even when a CLI pins an older Miniflare/workerd pair.
  workerdSecurity = callPackage ./pkgs/workerd-security.nix {};
  hermesCli = (llmAgentsPkgs.hermes-agent.override {nodejs = nodejs_24;}).overridePythonAttrs (old: {
    # Upstream's exact pins lag these patch releases; retain its import,
    # wrapper, subprocess and CLI checks when relaxing the metadata.
    pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["prompt_toolkit" "prompt-toolkit" "markdown"];
  });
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
  rtkCli = (llmAgentsPkgs.rtk.override {rustPlatform = securityRustPlatform;}).overrideAttrs (attrs: old: {
    patches = (old.patches or []) ++ [./pkgs/rtk/tls-dependencies.patch];
    cargoDeps = securityRustPlatform.fetchCargoVendor {
      inherit (attrs) src patches;
      name = "rtk-${attrs.version}";
      hash = "sha256-7K3KXakanei3+ersbSeI6P361MdndFKnb12q5qZXO0Y=";
    };
  });
  # DSH's native loader inspects V8 machine code. Nix-built Node on Apple
  # Silicon fails with Unsupported/no-getter; use the official build only
  # for this command, while keeping the runtime pinned in the Nix store.
  dshNode = stdenvNoCC.mkDerivation {
    pname = "dsh-node";
    version = "24.22.1";
    src = fetchurl {
      url = "https://nodejs.org/dist/v24.22.1/node-v24.22.1-darwin-arm64.tar.gz";
      hash = "sha256-icaCWT12zUQjP6U7FWMmTn3py7GJytFpE1xbT637wKc=";
    };
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin $out/share/licenses/node
      cp bin/node $out/bin/node
      cp LICENSE $out/share/licenses/node/
      runHook postInstall
    '';
    meta = {
      license = lib.licenses.mit;
      platforms = ["aarch64-darwin"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  };
  cursorNode =
    if system == "aarch64-darwin"
    then
      dshNode.overrideAttrs (_: {
        pname = "cursor-node";
        version = "26.12.1";
        src = fetchurl {
          url = "https://nodejs.org/dist/v26.12.1/node-v26.12.1-darwin-arm64.tar.gz";
          hash = "sha256-GQHVOZEsAq+hDRzBJpQ6iFWn7t6+gwEZRjRw215sWeg=";
        };
      })
    else
      nodejs-slim_26.overrideAttrs (_: {
        version = "26.12.1";
        src = fetchurl {
          url = "https://nodejs.org/dist/v26.12.1/node-v26.12.1.tar.xz";
          hash = "sha256-BT47KWhZttjZP5nvl/qc7BxO4XHHKWgQDGSZeMHb04w=";
        };
      });
  # Legacy llm-agents.nix#grok tracks the 1.0 feed. Unified is the 2.x CLI.
  grokCli = callPackage ./pkgs/grok-unified.nix {};
  cursorAgent = llmAgentsPkgs.cursor-agent.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + ''
        rm "$out/share/cursor-agent/node"
        ln -s ${cursorNode}/bin/node "$out/share/cursor-agent/node"
      '';
  });
  dshCli =
    if system == "aarch64-darwin"
    then
      writeShellScriptBin "dsh" ''
        exec ${dshNode}/bin/node --expose-internals \
          ${llmAgentsPkgs.dsh}/lib/node_modules/@deepseek-ai/dsh/lib/bin.js "$@"
      ''
    else llmAgentsPkgs.dsh.override {nodejs = nodejs_24;};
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
  playwrightCli = buildNpmPackage rec {
    pname = "playwright-cli";
    version = "0.1.22";

    src = fetchFromGitHub {
      owner = "microsoft";
      repo = "playwright-cli";
      rev = "v0.1.22";
      hash = "sha256-80xzHvf7BHGvoKvMdkGeNUsUrpZrpw5eryuQM8NKT/E=";
    };

    npmDepsHash = "sha256-mGD7a/v1cx/xPGZo8nN3WA40mYGgF/KzMKiGbvUeX4E=";
    dontNpmBuild = true;
    npmFlags = ["--ignore-scripts"];
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";

    meta = {
      description = "CLI for common Playwright actions";
      homepage = "https://github.com/microsoft/playwright-cli";
      license = lib.licenses.asl20;
      mainProgram = "playwright-cli";
    };
  };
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
  # Build with patched TLS dependencies; the official 2.1.0 binary embeds old webpki.
  bwsCli = bws;
  # Cursor Origin CLI (https://cursor.com/docs/origin/cli). Pin the public
  # stable artifact; `origin update` writes ~/.local/bin/origin and would
  # shadow this derivation. Bump version + hashes from the URLs baked into
  # https://downloads.cursor.com/origin/install.sh. Auth/config under
  # ~/.config/origin-cli/ stays unmanaged.
  originCli = stdenvNoCC.mkDerivation rec {
    pname = "origin-cli";
    version = "2026.10.20-17-18-04-26f4948";

    src = fetchurl (
      if system == "aarch64-darwin"
      then {
        url = "https://downloads.cursor.com/co/${version}/darwin-arm64/co.tar.gz";
        hash = "sha256-rM8swywT0vNFRgf+5SZO+AkaPY9EOjM3JtGP6bc9qHg=";
      }
      else if system == "x86_64-darwin"
      then {
        url = "https://downloads.cursor.com/co/${version}/darwin-x64/co.tar.gz";
        hash = "sha256-xEO8DZDDXt1GrDcRYUoT7gUOXx8sgOGySsFBGKAR8gs=";
      }
      else if system == "aarch64-linux"
      then {
        url = "https://downloads.cursor.com/co/${version}/linux-arm64/co.tar.gz";
        hash = "sha256-AX/MbbuNjcv2WDY4f4888L18pLR6M/F9P6tgYph4o+0=";
      }
      else if system == "x86_64-linux"
      then {
        url = "https://downloads.cursor.com/co/${version}/linux-x64/co.tar.gz";
        hash = "sha256-XfO2BZunlXB/4okjmDEt2KhH99U8cUgp/4F1rAWPw2c=";
      }
      else throw "origin-cli is unsupported on ${system}"
    );

    sourceRoot = ".";
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 origin "$out/bin/origin"
      runHook postInstall
    '';

    meta = {
      description = "Cursor Origin CLI";
      homepage = "https://cursor.com/docs/origin/cli";
      license = lib.licenses.unfree;
      mainProgram = "origin";
      platforms = ["aarch64-darwin" "x86_64-darwin" "aarch64-linux" "x86_64-linux"];
    };
  };
  slackCli = stdenvNoCC.mkDerivation rec {
    pname = "slack-cli";
    version = "4.9.0";

    src = fetchurl (
      if system == "aarch64-darwin"
      then {
        url = "https://downloads.slack-edge.com/slack-cli/slack_cli_${version}_macOS_arm64.tar.gz";
        hash = "sha256-CaX7jvZKeUpv8iNO3tGPn6T83yCg6RmerE04hvvff30=";
      }
      else if system == "x86_64-linux"
      then {
        url = "https://downloads.slack-edge.com/slack-cli/slack_cli_${version}_linux_64-bit.tar.gz";
        hash = "sha256-b7AFs9SfAurNKBrc/MtEZkjceEFx0OK46Au2SGc9aWo=";
      }
      else throw "slack-cli is unsupported on ${system}"
    );

    sourceRoot = ".";
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/slack "$out/bin/slack"
      runHook postInstall
    '';

    meta = {
      description = "Official command-line interface for creating and managing Slack apps";
      homepage = "https://docs.slack.dev/tools/slack-cli/";
      license = lib.licenses.asl20;
      mainProgram = "slack";
      platforms = ["aarch64-darwin" "x86_64-linux"];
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
  # Grok Bot desktop app (https://x.ai/bot). Not in nixpkgs, so wrap the
  # official AppImage; on macOS the Homebrew cask in nix/apps.nix installs
  # it instead. Bump: query
  # https://api2.cursor.sh/updates/api/update/linux-<x64|arm64>/sand/0.0.0/stable
  # for the new version, artifact URL, and sha256hash.
  grokBot = let
    pname = "grok-bot";
    version = "0.70.2";
    src = fetchurl (
      if system == "x86_64-linux"
      then {
        url = "https://downloads.cursor.com/grokbot/stable/52da656f56d317510ca65ad6af3d69a2cde461e0/linux/x64/Grok_Bot_${version}.AppImage";
        hash = "sha256-Y/7sjAuZdsslKJsTpchZjNuIK6nvLSks6ZDMQntGouA=";
      }
      else if system == "aarch64-linux"
      then {
        url = "https://downloads.cursor.com/grokbot/stable/52da656f56d317510ca65ad6af3d69a2cde461e0/linux/arm64/Grok_Bot_${version}.AppImage";
        hash = "sha256-WUHHFYqBgU9I1ahXzL7P3ZTdnK4g/GsB/coOkEFKIHA=";
      }
      else throw "grok-bot is unsupported on ${system}"
    );
    appimageContents = appimageTools.extract {inherit pname version src;};
  in
    appimageTools.wrapType2 {
      inherit pname version src;

      extraInstallCommands = ''
        install -Dm444 ${appimageContents}/grok-bot.desktop -t $out/share/applications
        substituteInPlace $out/share/applications/grok-bot.desktop \
          --replace-fail 'Exec=AppRun' 'Exec=grok-bot'
        cp -r ${appimageContents}/usr/share/icons $out/share/icons
      '';

      meta = {
        description = "AI teammates that work across your apps and tools";
        homepage = "https://x.ai/bot";
        license = lib.licenses.unfree;
        mainProgram = "grok-bot";
        platforms = ["x86_64-linux" "aarch64-linux"];
      };
    };
in
  [
    awscli2
    (callPackage ./pkgs/herdr-core.nix {})
    azure-cli
    alejandra
    antigravity-cli
    bat
    bitwarden-cli
    bwsCli
    bun
    cmake
    curl
    d2
    deadnix
    delta
    devinCli
    direnv
    bottom
    duf
    dust
    eza
    fd
    fzf
    gh
    git
    gitleaks
    gnumake
    gnupg
    google-cloud-sdk
    (callPackage ./pkgs/google-colab-cli.nix {})
    husky
    httpie
    hyperfine
    jq
    just
    kubectl
    nix-output-monitor
    nixd
    nodejs_24
    originCli
    openssl
    pkg-config
    pnpm
    python313
    procs
    ripgrep
    rustxng
    sd
    sops
    shellcheck
    shfmt
    (lib.hiPrio slackCli)
    (callPackage ./pkgs/speech-cpp.nix {})
    starship
    statix
    tealdeer
    (callPackage ./pkgs/textlint-ai-ja {})
    tokei
    rustup
    tmux
    tree
    unzip
    uv
    wget
    yq-go
    zoxide
    zstd
  ]
  ++ lib.optionals (!isDarwin) [
    grokBot
    kiro-cli
    obsidian
    slack
  ]
  ++ lib.optionals enableLlmAgents [
    agentBrowser
    llmAgentsPkgs.claude-code
    codexCli
    cursorAgent
    dshCli
    grokCli
    llmAgentsPkgs.hunk
    llmAgentsPkgs.herdr
    hermesCli
    llmAgentsPkgs.opencode
    (llmAgentsPkgs.pi.override {inherit bun;})
    rtkCli
  ]
  ++ lib.optionals (enableLlmAgents && system == "aarch64-darwin") [
    (callPackage ./pkgs/obscura.nix {})
  ]
  ++ lib.optionals enableSourceBuiltTools [
    mise
    playwrightCli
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
