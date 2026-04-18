{
  description = "somedice — AnyDice-compatible dice probability calculator CLI";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        generated = pkgs.swiftpm2nix.helpers ./nix;
      in {
        packages.default = pkgs.stdenv.mkDerivation {
          pname = "somedice";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = [ pkgs.swift pkgs.swiftpm ];

          configurePhase = ''
            export HOME=$TMPDIR
          '' + generated.configure;

          buildPhase = ''
            swift build -c release 2>&1
          '';

          installPhase = ''
            mkdir -p $out/bin
            cp .build/release/somedice $out/bin/somedice
          '';

          meta = with pkgs.lib; {
            description = "AnyDice-compatible dice probability calculator CLI";
            license = licenses.cc0;
            platforms = platforms.darwin;
          };
        };

        apps.default = flake-utils.lib.mkApp {
          drv = self.packages.${system}.default;
        };

        devShells.default = pkgs.mkShell {
          packages = [ pkgs.swift pkgs.swiftpm ];
          shellHook = ''
            echo "somedice dev shell — swift $(swift --version 2>&1 | head -1)"
          '';
        };
      }
    );
}
