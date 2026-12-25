{
  lib,
  pkgs,
  inputs,
  ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;

  # LiteLLM の価格表を flake input ではなく fetchurl で渡す
  ccusage = inputs.ccusage.packages.${system}.default.overrideAttrs {
    CCUSAGE_PRICING_JSON_PATH = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/BerriAI/litellm/89813239c4dadc032818ea0567bb13795ad5ee5c/model_prices_and_context_window.json";
      hash = "sha256-f1t0rIEubKFRMfoIU7uaHexQhPihvQb/BuD7xkyvMOA=";
    };
  };

  # ~/.claude/settings.json の初期値。Claude Code 自身も書き換えるファイルなので
  # symlink にはせず、既存の内容を優先して足りないキーだけ補う。
  defaults = (pkgs.formats.json { }).generate "claude-settings.json" {
    effortLevel = "medium";
    theme = "auto";
    statusLine = {
      type = "command";
      command = "ccstatusline";
      padding = 0;
      refreshInterval = 10;
    };
  };
  seed = pkgs.writeShellScript "seed-claude-settings" ''
    set -eu
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.jq
      ]
    }
    dir="$HOME/.claude"
    target="$dir/settings.json"
    mkdir -p "$dir"
    tmp=$(mktemp "$dir/settings.json.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    if [ -s "$target" ]; then
      if ! jq -s '.[0] * .[1]' ${defaults} "$target" > "$tmp"; then
        echo "claude: $target を JSON として読めないため変更しません" >&2
        exit 0
      fi
    else
      cat ${defaults} > "$tmp"
    fi
    mv -f "$tmp" "$target"
  '';
in
{
  home.packages = [
    inputs.nix-claude-code.packages.${system}.default
    ccusage
    inputs.llm-agents.packages.${system}.ccstatusline
  ];

  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${seed}
  '';
}
