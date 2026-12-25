{ ... }:
{
  programs.fastfetch = {
    enable = true;
    settings = {
      display = {
        color = {
          keys = "38;2;255;175;215";
          output = "default";
        };
        key = {
          width = 12;
        };
        separator = "  ";
      };
      logo = {
        color = {
          "1" = "38;2;255;175;215";
          "2" = "38;2;200;170;255";
          "3" = "38;2;170;235;210";
        };
        padding = {
          left = 2;
          right = 3;
          top = 1;
        };
        source = "$1      ∧＿∧\n$1    （ $2｡･ω･｡$1）  $2♡\n$1   ／  つ$3🌸$1つ\n$1  （_＿⌒）_）\n$2    ・゜゜・。\n";
        type = "data";
      };
      modules = [
        {
          format = "{#38;2;200;170;255}✧ {user-name}{#38;2;255;175;215} ♡ {#38;2;200;170;255}{host-name} ✧";
          type = "title";
        }
        {
          format = "{#38;2;255;175;215}╭───────── ⋆｡ﾟ☁︎｡⋆｡ ﾟ☾ ﾟ｡⋆ ─────────╮";
          type = "custom";
        }
        {
          key = " os";
          keyColor = "38;2;255;175;215";
          type = "os";
        }
        {
          key = " kernel";
          keyColor = "38;2;255;175;215";
          type = "kernel";
        }
        {
          key = " wm";
          keyColor = "38;2;255;175;215";
          type = "wm";
        }
        {
          key = " term";
          keyColor = "38;2;255;175;215";
          type = "terminal";
        }
        {
          key = " shell";
          keyColor = "38;2;255;175;215";
          type = "shell";
        }
        {
          key = "󰏗 pkgs";
          keyColor = "38;2;255;175;215";
          type = "packages";
        }
        {
          key = "󰅐 uptime";
          keyColor = "38;2;255;175;215";
          type = "uptime";
        }
        {
          key = " cpu";
          keyColor = "38;2;255;175;215";
          showPeCoreCount = true;
          type = "cpu";
        }
        {
          hideType = "integrated";
          key = "󰢮 gpu";
          keyColor = "38;2;255;175;215";
          type = "gpu";
        }
        {
          key = " memory";
          keyColor = "38;2;255;175;215";
          type = "memory";
        }
        {
          folders = "/";
          key = "󰋊 disk";
          keyColor = "38;2;255;175;215";
          type = "disk";
        }
        {
          key = "󰂄 battery";
          keyColor = "38;2;255;175;215";
          type = "battery";
        }
        {
          format = "{#38;2;255;175;215}╰───────── ♡ ₊˚ ✧ ‿︵‿ ✧ ˚₊ ♡ ─────────╯";
          type = "custom";
        }
        {
          paddingLeft = 4;
          symbol = "circle";
          type = "colors";
        }
      ];
    };
  };
}
