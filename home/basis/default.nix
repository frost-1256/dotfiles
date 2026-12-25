# BasisVR (Unity 製のソーシャル VR) のクライアント。GitHub Actions の artifact を
# basis-update で ~/.local/share/basis に取得し、basis で起動する。
{ pkgs, ... }:
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "basis-update";
      runtimeInputs = with pkgs; [
        gh
        curl
        aria2
        unzip
        coreutils
      ];
      text = builtins.readFile ./basis-update.sh;
    })
    (pkgs.writeShellApplication {
      name = "basis";
      text = builtins.readFile ./basis.sh;
    })
  ];
}
