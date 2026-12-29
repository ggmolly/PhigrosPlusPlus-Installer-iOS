# everything the Makefile calls but gpg and ssh, loaded by direnv (.envrc)
let
  # pinned like mod/shell.nix, so everyone builds the same package from the same release
  nixpkgs = fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/13e53762c5afaf384d4614e94527a9ccfafe41d0.tar.gz";
    sha256 = "sha256-pgG/CO+txdf2sA2z6DsM+2G3F9ajfIp/3BMC4wfKMDY=";
  };
  pkgs = import nixpkgs { };
  iosSdk = pkgs.fetchzip {
    url = "https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS16.5.sdk.tar.xz";
    stripRoot = false;
    hash = "sha256-g7WXMcwMeJMzRZPm3QVL5iIRPQjJEv8mT1/laFPqk8Y=";
  };
in
pkgs.mkShell {
  packages = with pkgs; [ llvmPackages.clang-unwrapped llvmPackages.lld ldid dpkg curl librsvg zstd openssl ];
  IOS_SDK = "${iosSdk}/iPhoneOS16.5.sdk";
}
