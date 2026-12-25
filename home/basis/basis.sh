dir="${XDG_DATA_HOME:-$HOME/.local/share}/basis/current"
if [[ ! -x "$dir/BasisVR.x86_64" ]]; then
  echo "basis: 未インストール。先に basis-update を実行する" >&2
  exit 1
fi

# 既定の接続先: ~/.config/basis/server.conf (BASIS_SERVER / BASIS_PASSWORD / BASIS_NAME)。
# 現行ビルドにはサーバーメニューが無いので、クライアントの --connection=host:port#password で渡す
conf="${XDG_CONFIG_HOME:-$HOME/.config}/basis/server.conf"
BASIS_SERVER="" BASIS_PASSWORD="" BASIS_NAME=""
if [[ -f "$conf" ]]; then
  # shellcheck source=/dev/null
  . "$conf"
fi
server="$BASIS_SERVER" password="$BASIS_PASSWORD" name="$BASIS_NAME"

args=()
while (($#)); do
  case "$1" in
    --vr) args+=(--force-OpenXRLoader) ;;
    --desktop) args+=(--disable-OpenXRLoader --disable-OpenVRLoader) ;;
    --server)
      server="${2:?--server host[:port]}"
      shift
      ;;
    --password)
      password="${2:?--password <pw>}"
      shift
      ;;
    --name)
      name="${2:?--name <表示名>}"
      shift
      ;;
    --offline) server="" ;;
    -h | --help)
      echo "usage: basis [--vr|--desktop] [--server host[:port]] [--password pw] [--name 表示名] [--offline] [unity args...]" >&2
      echo "既定値は $conf (BASIS_SERVER= / BASIS_PASSWORD= / BASIS_NAME=)" >&2
      exit 0
      ;;
    --)
      shift
      break
      ;;
    *) break ;;
  esac
  shift
done

# 表示名は Basis が persistentDataPath の CachedUserName.BAS (JSON) から読む。未設定だと自動接続しない
if [[ -n "$name" ]]; then
  data="$HOME/.config/unity3d/Basis Unity/Basis Unity"
  mkdir -p "$data"
  printf '{"String":"%s"}' "${name//\"/\\\"}" > "$data/CachedUserName.BAS"
fi

if [[ -n "$server" ]]; then
  # ポート省略時はクライアントが _basis._udp SRV → 4296 の順で解決する
  args+=("--connection=$server${password:+#$password}")
  echo "basis: $server に接続します" >&2
fi

cd "$dir"
exec ./BasisVR.x86_64 "${args[@]}" "$@"
