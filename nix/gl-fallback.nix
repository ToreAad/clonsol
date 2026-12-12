# A shell snippet that lets SDL find a GPU driver outside NixOS.
#
# nixpkgs' SDL2 is sdl2-compat over SDL3, and under Wayland SDL3 builds
# every renderer, the software one included, on EGL. libglvnd in the store
# looks for EGL vendors under /run/opengl-driver, which only NixOS has, so
# on Fedora no renderer can be created. Where that directory is missing and
# the user has not chosen a vendor, point libglvnd at Mesa from nixpkgs
# (Intel and AMD GPUs; proprietary NVIDIA drivers still need nixGL).
{ lib, stdenv, mesa }:
lib.optionalString stdenv.hostPlatform.isLinux ''
  if [ ! -e /run/opengl-driver ] \
     && [ -z "''${__EGL_VENDOR_LIBRARY_FILENAMES-}''${__EGL_VENDOR_LIBRARY_DIRS-}" ]; then
    export __EGL_VENDOR_LIBRARY_FILENAMES=${mesa}/share/glvnd/egl_vendor.d/50_mesa.json
  fi
''
