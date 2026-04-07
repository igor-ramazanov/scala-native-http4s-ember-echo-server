{
  # Not using github:typelevel/typelevel-nix, because I had problems with Scala Native linking
  inputs = {
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-utils.url = "github:numtide/flake-utils";
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    {
      devshell,
      flake-utils,
      nixpkgs,
      self,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;

          overlays = [
            devshell.overlays.default

            # Reusing the same JDK for all tools for consistency
            (
              final: prev:
              let
                jre = prev.graalvmPackages.graalvm-ce;
              in
              {
                bloop = prev.bloop.override { inherit jre; };
                coursier = prev.coursier.override { inherit jre; };
                metals = prev.metals.override { inherit jre; };
                sbt = prev.sbt.override { inherit jre; };
                scala-cli = prev.scala-cli.override { inherit jre; };
                scalafix = prev.scalafix.override { jre8 = jre; };
                scalafmt = prev.scalafmt.override { inherit jre; };
              }
            )
          ];
        };

        # Utility imports
        inherit (pkgs.lib)
          attrsToList
          concatStringsSep
          getDev
          getLib
          map
          ;

        # Latest LLVM from nixpkgs-unstable
        llvm = pkgs.llvmPackages_22;

        scalaTools = [
          pkgs.bloop
          pkgs.coursier
          pkgs.metals
          pkgs.sbt
          pkgs.scala-cli
          pkgs.scalafix
          pkgs.scalafmt
        ];

        # Native libraries for linking with the Scala Native app
        nativeLibraries = [
          # Standard C++ lib
          llvm.libcxx
          # Required by Scala Native
          pkgs.zlib
          # Required when using boehm GC
          pkgs.boehmgc
          # Maybe needed for fs2 / http4s
          pkgs.liburing
          pkgs.openssl
          pkgs.s2n-tls
        ];
        scalaNativeEnvVars = {
          # A path to the `/bin` dir of `clang` installation
          LLVM_BIN = "${llvm.clang}/bin";
          # `:`-joined `/include/` dirs for each native library
          C_INCLUDE_PATH = concatStringsSep ":" (map (dep: "${getDev dep}/include") nativeLibraries);
          # `:`-joined `/lib/` dirs for each native library
          LIBRARY_PATH = concatStringsSep ":" (map (dep: "${getLib dep}/lib") nativeLibraries);
        };
      in
      {
        formatter = pkgs.nixfmt-rfc-style;
        devShell = pkgs.devshell.mkShell {
          name = "scala-native-http4s-ember-echo-server";
          packages = scalaTools ++ nativeLibraries;
          env = (attrsToList scalaNativeEnvVars);
        };
      }
    );
}
