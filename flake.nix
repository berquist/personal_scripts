{
  description = "Personal scripts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    systems.url = "github:nix-systems/default";
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    # Only for its hook manifest, which nixpkgs does not have.
    pre-commit-shfmt = {
      url = "github:scop/pre-commit-shfmt";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      pre-commit-shfmt,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        checks.prek = pkgs.callPackage ./nix/prek-check.nix {
          src = self;
          inherit pre-commit-shfmt;
        };

        devShells.default = pkgs.mkShellNoCC {
          packages = with pkgs; [
            bash-language-server
            nixd
            prek
            shellcheck
            ty
            uv
          ];
          shellHook = ''
            prek install --quiet
          '';
        };
      }
    );
}
