{
  description = "Development environment for Agents for Rex";

  inputs = {
    rex.url = "https://pkgs.superlogical.com/rex/nix/preview/1.1.0-preview.4.tar.gz";
    nixpkgs.follows = "rex/nixpkgs";
  };

  outputs =
    {
      self,
      rex,
      nixpkgs,
    }:
    let
      forEachSystem = nixpkgs.lib.genAttrs (builtins.attrNames rex.packages);
      checkTools = pkgs: [
        rex.packages.${pkgs.stdenv.hostPlatform.system}.default
        pkgs.lua
        pkgs.jq
        pkgs.luaPackages.luacheck
        pkgs.stylua
        pkgs.shellcheck
        pkgs.nixfmt
        (pkgs.python3.withPackages (ps: [ ps.websockets ]))
      ];
    in
    {
      packages = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.runCommand "rex-agents" { } ''
            root="$out/share/rex-agents"
            mkdir -p "$root/agents" "$root/examples"
            cp ${./agents}/*.lua "$root/agents/"
            cp ${./examples/init.lua} "$root/examples/init.lua"
            cp ${./install.sh} "$root/install.sh"
            cp ${./LICENSE} "$root/LICENSE"
          '';
        }
      );

      devShells = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = checkTools pkgs ++ [
              pkgs.luaPackages.busted
            ];
          };
        }
        // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          record = pkgs.mkShell {
            packages = checkTools pkgs ++ [
              pkgs.ffmpeg-full
              pkgs.xterm
              pkgs.xvfb-run
            ];
            FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; };
          };
        }
      );

      checks = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          foundation =
            pkgs.runCommand "rex-agents-foundation"
              {
                nativeBuildInputs = checkTools pkgs;
              }
              ''
                export HOME="$TMPDIR"
                cd ${./.}
                nixfmt --check flake.nix
                python3 tests/docs.py
                stylua --check examples agents
                luacheck examples agents --globals rex
                shellcheck install.sh tests/*.sh demo/*.sh
                REX_SERVER=invalid REX_BLOCK=private REX_CONFIG=/missing DEMO_CANARY=private bash demo/run.sh check
                bash tests/registration.sh
                REX_AGENTS_DIST=${self.packages.${system}.default}/share/rex-agents bash tests/jump.sh install
                lua tests/discovery.lua
                lua tests/pairing.lua
                lua tests/state.lua
                lua tests/live.lua
                bash tests/jump.sh live
                bash tests/jump.sh parked
                bash tests/jump.sh conversations
                bash tests/jump.sh resume
                bash tests/jump.sh tags
                bash tests/jump.sh remote_tags
                bash tests/jump.sh discovery
                bash tests/jump.sh servers
                bash tests/jump.sh latency
                bash tests/jump.sh outage
                bash tests/jump.sh settings
                bash tests/jump.sh render
                bash tests/jump.sh park
                bash tests/jump.sh return
                bash tests/jump.sh methods
                bash tests/jump.sh
                touch "$out"
              '';
        }
      );
    };
}
