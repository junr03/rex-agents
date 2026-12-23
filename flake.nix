{
  description = "Development environment for Agents for Rex";

  inputs = {
    rex.url = "https://pkgs.superlogical.com/rex/nix/preview/1.1.0-preview.3.tar.gz";
    nixpkgs.follows = "rex/nixpkgs";
  };

  outputs =
    { rex, nixpkgs, ... }:
    let
      forEachSystem = nixpkgs.lib.genAttrs (builtins.attrNames rex.packages);
      checkTools = pkgs: [
        rex.packages.${pkgs.stdenv.hostPlatform.system}.default
        pkgs.jq
        pkgs.luaPackages.luacheck
        pkgs.stylua
        pkgs.shellcheck
        pkgs.nixfmt
      ];
    in
    {
      devShells = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = checkTools pkgs ++ [
              pkgs.lua
              pkgs.luaPackages.busted
            ];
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
                stylua --check examples
                luacheck examples --globals rex
                shellcheck tests/registration.sh
                bash tests/registration.sh
                touch "$out"
              '';
        }
      );
    };
}
