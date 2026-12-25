usage() {
  echo "usage: basis-update [branch] [--before <ISO 日時>] [--id <artifact id>]" >&2
  exit 2
}
branch=developer
before=""
want_id=""
while (($#)); do
  case "$1" in
    --before)
      before="${2:?}"
      shift 2
      ;;
    --id)
      want_id="${2:?}"
      shift 2
      ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      branch="$1"
      shift
      ;;
  esac
done
dir="${XDG_DATA_HOME:-$HOME/.local/share}/basis"
mkdir -p "$dir"

# fork の PR が上げた artifact を拾わないよう、本家リポジトリの run に限る。
# 新しい順に返るので、条件に合う最初の 1 件を取る (--before / --id は古いページまで辿る)
repo_id=$(gh api "repos/BasisVR/Basis" --jq .id)
read -r id sha created < <(gh api --paginate "repos/BasisVR/Basis/actions/artifacts?per_page=100&name=Basis-Client-StandaloneLinux64" \
  --jq ".artifacts[] | select(.expired | not)
        | select(.workflow_run.head_repository_id == $repo_id)
        | select(if \"$want_id\" != \"\" then (.id | tostring) == \"$want_id\"
                 else .workflow_run.head_branch == \"$branch\"
                      and (\"$before\" == \"\" or .created_at < \"$before\") end)
        | \"\(.id) \(.workflow_run.head_sha) \(.created_at)\"" | head -n1) || true
if [[ -z "${id:-}" ]]; then
  echo "basis-update: 条件に合う有効な artifact が見つからない (branch=$branch before=$before id=$want_id)" >&2
  exit 1
fi

if [[ -f "$dir/current/.artifact-id" && "$(cat "$dir/current/.artifact-id")" == "$id" ]]; then
  echo "最新です: $branch ${sha:0:7} ($created)"
  exit 0
fi

echo "ダウンロード中: $branch ${sha:0:7} ($created) artifact $id"
tmp=$(mktemp -d "$dir/.tmp.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# gh api で直接落とすと 1 本の接続で ~200KB/s しか出ないので、
# 302 先の署名付き blob URL (有効期限 1 分程度) を取り出して aria2c で並列取得する
url=$(curl -fsS -o /dev/null -w '%{redirect_url}' \
  -H "Authorization: Bearer $(gh auth token)" \
  "https://api.github.com/repos/BasisVR/Basis/actions/artifacts/$id/zip")
if [[ -z "$url" ]]; then
  echo "basis-update: artifact のダウンロード URL を取得できない" >&2
  exit 1
fi
aria2c -x16 -s16 -k1M --console-log-level=warn --summary-interval=0 --download-result=hide \
  -d "$tmp" -o client.zip "$url"
mkdir "$tmp/out"
unzip -q "$tmp/client.zip" -d "$tmp/out"
rm "$tmp/client.zip"

# 実行ファイルの位置 (zip 直下か 1 段下か) を吸収する
exe=$(find "$tmp/out" -maxdepth 2 -type f -name BasisVR.x86_64 -print -quit)
if [[ -z "$exe" ]]; then
  echo "basis-update: artifact 内に BasisVR.x86_64 が無い" >&2
  exit 1
fi
chmod +x "$exe"
root=$(dirname "$exe")
echo "$id" > "$root/.artifact-id"
echo "$branch $sha $created" > "$root/.version"

dest="$dir/builds/$id"
mkdir -p "$dir/builds"
rm -rf "$dest"
mv "$root" "$dest"
ln -sfn "builds/$id" "$dir/current"

# 古いビルドは直前の 1 つだけ残す (戻したい時は current を張り替える)
find "$dir/builds" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' \
  | sort -rn | tail -n +3 | cut -d' ' -f2- | xargs -r rm -rf

echo "インストール完了: $dest"
