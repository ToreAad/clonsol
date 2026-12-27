# A shell snippet that lets SDL find a graphics driver outside NixOS.
#
# libglvnd in the store looks for drivers under /run/opengl-driver, which only
# NixOS has. Where that is missing and the user has not chosen a driver, point
# it at Mesa from nixpkgs (Intel and AMD; NVIDIA's own driver needs nixGL).
# Under X11 SDL would use GLX, which has no such setting, so it is told to use EGL.
{ lib, stdenv, mesa }:
lib.optionalString stdenv.hostPlatform.isLinux ''
  if [ ! -e /run/opengl-driver ] \
     && [ -z "''${__EGL_VENDOR_LIBRARY_FILENAMES-}''${__EGL_VENDOR_LIBRARY_DIRS-}" ]; then
    export __EGL_VENDOR_LIBRARY_FILENAMES=${mesa}/share/glvnd/egl_vendor.d/50_mesa.json
    export SDL_VIDEO_FORCE_EGL=''${SDL_VIDEO_FORCE_EGL-1}
  fi
''
