{
  description = "LaTeX toolchain for the DAIR3 workshop documents";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      lib = pkgs.lib;

      # Top-level documents, relative to the repo root. texbuild with no args builds all of them.
      docs = [
        "curriculum/2026DAIR3_Curriculum.tex"
        "curriculum/DAIR3_Curriculum.tex"
        "data_challenge/2026DAIR3_DataChall_Pre-reqs.tex"
      ];
      # Aux files go to <doc dir>/build; the PDF lands next to the .tex, where the repo tracks it.
      auxDir = "build";
      # -cd runs latexmk from the document's folder so the ../common/ paths resolve.
      latexmkFlags = "-pdf -cd -interaction=nonstopmode -halt-on-error -file-line-error -synctex=1 -auxdir=${auxDir}";

      tex = pkgs.texliveMedium.withPackages (
        ps: with ps; [
          latexmk
          collection-latexextra # vmargin, morefloats, tcolorbox, sidecap, ccaption, background, ...
          collection-pictures # tikz libraries
          fontawesome5
        ]
      );

      # Expand no args to the default docs, run from the repo root.
      withDocs = ''
        if [ "$#" -eq 0 ]; then
          cd "$(git rev-parse --show-toplevel)"
          set -- ${lib.escapeShellArgs docs}
        fi
      '';

      texbuild = pkgs.writeShellApplication {
        name = "texbuild";
        runtimeInputs = [
          tex
          pkgs.git
        ];
        text = withDocs + ''
          for f in "$@"; do latexmk ${latexmkFlags} "$f"; done
        '';
      };
      texwatch = pkgs.writeShellApplication {
        name = "texwatch";
        runtimeInputs = [ tex ];
        text = ''
          if [ "$#" -ne 1 ]; then echo "usage: texwatch <doc.tex>" >&2; exit 1; fi
          latexmk ${latexmkFlags} -pvc -view=none "$1"
        '';
      };
      texclean = pkgs.writeShellApplication {
        name = "texclean";
        runtimeInputs = [
          tex
          pkgs.git
        ];
        # -c keeps the PDF since the repo tracks it; aux dir is removed afterwards.
        text = withDocs + ''
          for f in "$@"; do
            latexmk -c -cd -auxdir=${auxDir} "$f"
            rm -rf "$(dirname "$f")/${auxDir}"
          done
        '';
      };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          tex
          texbuild
          texwatch
          texclean
        ];
      };

      # Clean-room build of all docs: nix build -> result/<doc path>.pdf
      packages.${system}.default = pkgs.stdenvNoCC.mkDerivation {
        name = "dair3-pdfs";
        src = self;
        nativeBuildInputs = [ tex ];
        buildPhase = ''
          export HOME="$TMPDIR"
          for f in ${lib.escapeShellArgs docs}; do latexmk ${latexmkFlags} "$f"; done
        '';
        installPhase = lib.concatMapStrings (f: ''
          install -Dm644 ${lib.removeSuffix ".tex" f}.pdf $out/${lib.removeSuffix ".tex" f}.pdf
        '') docs;
      };
    };
}
