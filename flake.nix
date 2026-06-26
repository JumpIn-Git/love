{
  inputs = {
    nixpkgs.url = "flake:nixpkgs";
  };

  outputs = {nixpkgs, ...}: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
  in {
    devShells.${system}.default = pkgs.mkShellNoCC {
      packages = [
        (pkgs.luajit.withPackages (p: with p; [luaposix readline argparse]))
      ];
    };
  };
}
