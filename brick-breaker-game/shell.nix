
{ pkgs ? import <nixpkgs> {} }:

let
  libs = with pkgs; [
    wayland
    wayland-protocols
    wayland-scanner
    libxkbcommon
    libdecor
    libGL
  ];
in
pkgs.mkShell {
  packages = with pkgs; [
    pkg-config
  ] ++ libs;

  LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath libs;

  SDL_VIDEODRIVER = "wayland";
}
