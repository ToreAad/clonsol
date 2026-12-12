# Common Lisp libraries that nixpkgs does not have, built with SBCL.
#
# Takes `sbcl` and returns an attribute set of extra packages. Each one is
# added to the SBCLs of the dev shell, the checks and the executable, next
# to the libraries taken from `sbcl.pkgs`.
#
# To add a library, give it an entry built with sbcl.buildASDFSystem:
#
#   example-lib = sbcl.buildASDFSystem {
#     pname = "example-lib";            # the ASDF system name
#     version = "0.1.0";
#     src = fetchFromGitHub {
#       owner = "someone";
#       repo = "example-lib";
#       rev = "v0.1.0";
#       hash = "sha256-...";            # nix prints the right hash on first build
#     };
#     lispLibs = with sbcl.pkgs; [ alexandria ];  # its Lisp dependencies
#     nativeLibs = [ ];                 # C libraries it loads through CFFI
#   };
#
# then add "example-lib" to :depends-on in clonsol.asd.
{ sbcl, fetchFromGitHub }:
{
}
