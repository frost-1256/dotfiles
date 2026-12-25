# 自作ターミナル odango (flake input、HM モジュールは上流の nix/hm-module.nix)。
{ inputs, ... }:
{
  imports = [ inputs.odango.homeModules.default ];

  programs.odango = {
    enable = true;
    # ログイン時に待機プロセスを起動し、最初の窓から即座に開くようにする
    prewarm.atLogin = true;
    settings = {
      animation = true;
      animation_speed = 2.5;
      background_blur = true;
      background_image_fit = "cover";
      background_opacity = 0.5;
      background_opacity_cells = true;
      cursor_blink = false;
      cursor_style = "block";
      enable_modules = true;
      font_family = "HackGen Console NF";
      font_family_bold = "HackGen Console NF:style=Regular";
      font_family_bold_italic = "HackGen Console NF:style=Regular";
      font_size = 16.0;
      inactive_pane_dim = 0.3;
      keybindings = "vim-like";
      minimum_contrast = 1.0;
      padding = 12.0;
      pane_gap = 3.0;
      shell = "zsh";
      theme = "dracula";
      window_decorations = false;
      colors = {
        background = "#101010";
        tab_bar_background = "#101010";
      };
    };
  };
}
