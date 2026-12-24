{
  description = "goadr: run and steer coding agents on your own computer";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      release = builtins.fromJSON (builtins.readFile ./release.json);
      systems = {
        x86_64-linux = "x86_64";
        aarch64-linux = "aarch64";
      };
      each = make: nixpkgs.lib.mapAttrs (system: arch: make nixpkgs.legacyPackages.${system} arch) systems;
    in
    {
      packages = each (
        pkgs: arch:
        let
          file =
            name:
            pkgs.fetchurl {
              url = "https://github.com/goadrdev/releases/releases/download/${release.version}/${name}";
              sha256 = release.files.${name};
            };
          app = "goadr-desktop-linux-${arch}.tar.gz";
          hasApp = release.files ? ${app};
          meta = {
            homepage = "https://goadrdev.github.io";
            license = pkgs.lib.licenses.asl20;
            mainProgram = "goadr";
            platforms = builtins.attrNames systems;
            sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
          };
          make =
            withApp:
            pkgs.stdenv.mkDerivation {
              pname = if withApp then "goadr" else "goadr-cli";
              version = pkgs.lib.removePrefix "v" release.version;
              srcs = [ (file "goadr-linux-${arch}.tar.gz") ] ++ pkgs.lib.optional withApp (file app);
              sourceRoot = ".";
              dontStrip = true;
              nativeBuildInputs = pkgs.lib.optionals withApp [ pkgs.autoPatchelfHook ];
              buildInputs = pkgs.lib.optionals withApp [
                pkgs.fontconfig
                pkgs.freetype
                pkgs.libxcb
                pkgs.libxkbcommon
                pkgs.stdenv.cc.cc.lib
              ];
              # Opened while it runs, so nothing in the file says that it needs them.
              runtimeDependencies = pkgs.lib.optionals withApp [
                pkgs.wayland
                pkgs.vulkan-loader
                pkgs.libGL
              ];
              # The programs find each other in one folder.
              installPhase = ''
                runHook preInstall
                install -Dm755 -t $out/libexec/goadr goadr/goadr goadr/goadr-core goadr/goadr-holder
                install -Dm644 -t $out/share/doc/goadr goadr/LICENSE goadr/THIRD_PARTY.txt
                mkdir -p $out/bin
                ln -s $out/libexec/goadr/goadr $out/bin/goadr
              ''
              + pkgs.lib.optionalString withApp ''
                install -Dm755 -t $out/libexec/goadr goadr-desktop/goadr-app
                install -Dm644 goadr-desktop/goadr.png $out/share/icons/hicolor/256x256/apps/goadr.png
                install -Dm644 goadr-desktop/goadr.desktop $out/share/applications/goadr.desktop
                substituteInPlace $out/share/applications/goadr.desktop --replace-fail "Exec=goadr-desktop" "Exec=goadr"
              ''
              + "runHook postInstall";
              inherit meta;
            };
        in
        {
          cli = make false;
          default = make hasApp;
        }
      );
    };
}
