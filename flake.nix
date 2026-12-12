{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay.url = "github:oxalica/rust-overlay";
    crane.url = "github:ipetkov/crane";
  };

  outputs = { self, nixpkgs, flake-utils, rust-overlay, crane }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        overlays = [ (import rust-overlay) ];
        pkgs = import nixpkgs { inherit system overlays; };

        rustToolchain =
          pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml;

        # The build toolchain plus what editors need: the standard library's
        # source and a matching rust-analyzer. `override` replaces the file's
        # components, so they are read back and extended.
        devToolchain = rustToolchain.override {
          extensions =
            (builtins.fromTOML (builtins.readFile ./rust-toolchain.toml)).toolchain.components
            ++ [ "rust-src" "rust-analyzer" ];
        };

        gitRev = self.shortRev or null;

        build = import ./nix/build.nix { inherit pkgs crane rustToolchain gitRev; };

        packaging = import ./nix/package.nix {
          inherit pkgs;
          inherit (build) packages;
        };

      in
      {
        packages = {
          hanko              = build.packages.${build.defaultTarget};
          default            = build.packages.${build.defaultTarget};
          rust-toolchain     = devToolchain;
          nix-direnv         = pkgs.nix-direnv;
          release-artifacts  = packaging.releaseArtifacts;
          release-containers = packaging.releaseContainers;
        } // build.packages
          // pkgs.lib.mapAttrs'
            (target: archive: pkgs.lib.nameValuePair "archive-${target}" archive)
            packaging.archives
          // pkgs.lib.mapAttrs'
            (target: img: pkgs.lib.nameValuePair "container-${target}" img)
            packaging.containerImages;

        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            devToolchain
            cargo-deny
            git
            just
            gh
          ];
        };
      }
    );
}
