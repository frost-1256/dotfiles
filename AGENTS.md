# AGENTS.md

spring (haru) の NixOS dotfiles リポジトリ。作業中に新しいクセ・罠を見つけたらこのファイルに追記すること。

## 基本構成

- Flake は `flake.nix`（git root は `~/dotfiles`）
- ホスト: `spring-t14-gen6`（ThinkPad T14 Gen6 / Intel）。ユーザーは `spring`
- nixpkgs は `nixos-unstable-small`、カーネル `linuxPackages_cachyos`（chaotic-nyx、modules/system.nix）、stateVersion `26.11`（system/home 両方）
- ディレクトリ役割:
  - `hosts/<host>/` — ホスト固有設定 + generated な `hardware-configuration.nix`
  - `modules/` — システム側機能モジュール。`base.nix`（全ホスト共通: user/zsh/nix gc/locale/closure 削減）← `system.nix`（デスクトップ 2 台共通: カーネル・scx・ananicy・NM・bluetooth・graphics・fonts・audio 等）← `hosts/<host>` の順に積む。`fprintd.nix` は t14 専用（センサがあるのは t14 だけ）
  - `home/` — home-manager モジュール（アプリごとに `default.nix` + 細分化ファイル）
  - `users/spring/` — `home.nix`（NixOS用 HM）/ `home-portable.nix`（非NixOS用 HM）/ `home/core.nix`（共通: username, homeDirectory, stateVersion）。`home/git`（git / gpg）は NixOS・portable 共通。システム側のユーザー定義は `modules/base.nix`（extraGroups は system.nix / lxc 側で足す）

## ビルド・再構築

- rebuild は既定で `sudo nixos-rebuild switch` を**直接実行**する（認証は指紋 fprintd）
- nixos-rebuild skill（tmux 経由）は **指紋認証ができなかった場合** と **ユーザーが明示的に tmux 使用を指示した場合のみ** 使う。手順: root shell が開いた tmux セッション `nixos-rebuild` へ `sudo nixos-rebuild switch 2>&1 | tee /tmp/rebuild-output` を送り、`/tmp/rebuild-output` を読む。セッションが無ければ自分で作らずユーザーに起動を依頼
- 構文・評価チェックは `nix flake check` / `nix eval .#nixosConfigurations.spring-t14-gen6`（書き込み禁止なら `--no-write-lock-file` 併用）で可
- 早めの構文チェックは `nix-instantiate --parse <file>.nix`（評価しない。ファイル単位のタイポ検出に便利）
- フォーマッタは **`pkgs.nixfmt`**（home/shell/default.nix で導入済み、CI なし）。旧 `nixfmt-rfc-style` は `pkgs.nixfmt` と同一になり deprecated 警告が出るため使わない。編集後は `nixfmt $(git ls-files '*.nix')` で整形、`--check` 付きで差分確認できる。スタイルは nixfmt 準拠（2 インデント）なので手書き時も周りに合わせる
- `flake.lock` はコミット済み。明示的な依頼なく `nix flake update` しない
- **罠**: `inputs.<name>` の宣言だけコメントアウトして outputs 引数・モジュール参照・lock を残すと、全ビルドが lock 更新時の `cannot find flake 'flake:<name>'` で落ちる（2026-10-11 実測）。外すなら3箇所まとめて消す、使うなら宣言を戻す
- **罠**: `modules/system.nix` の `nix.settings` は完成系の `/etc/nix/nix.conf` にしか効かず、`nixos-install` 実行中の ISO 側 nix には効かない。新規インストールで chaotic カーネル等のソースビルドを避けるため flake 直下に `nixConfig`（extra-substituters / extra-trusted-public-keys）を置いている。インストール時は `nixos-install --accept-flake-config --flake .#<host>` で有効化する。`nixConfig` が無い状態で `--accept-flake-config` を付けても何も起きない（フラグ無しだと `ignoring untrusted flake configuration` で無視される。2026-10-12 実測）
- `nix.settings.substituters` / `trusted-public-keys` に cache.nixos.org を書かない。NixOS の既定値と連結して重複するだけ（lxc-aarch64 の eval で既定提供を確認済み）
- `cachix.nix` + `cachix/` は `cachix use` の残骸でどこからも import されていなかったため削除済み（2026-10-12）。復活させない
- **ホスト名は 2026-11-16 に `spring-desktop` → `spring-b550m-pro4` へ改名 (マザーボード ASRock B550M Pro4 から)。改名前の世代で動いている機体で初めて切り替える時は hostname からの自動選択が効かないので `sudo nixos-rebuild switch --flake .#spring-b550m-pro4` と明示する**
- **spring-b550m-pro4 の現行構成は Ryzen 5 5600X / DDR4-3800 32GB / RTX 3080 10GB (2026-11-16 に GTX 1080 から換装)。方針は省電力無視の性能・レイテンシ最優先**。`hosts/spring-b550m-pro4/default.nix` で nvidia `latest` + `open = true` + `powerManagement` + persistenced、governor=performance、`amd_pstate=active`、`pcie_aspm.policy=performance`、CachyOS LTO カーネルを `cachyOverride { cachyVars = ltoVars // { _processor_opt = "GENERIC_V3"; }; }` で x86-64-v3 向けに再ビルド (nyx-cache に無いので初回はローカルで LTO ビルド)。**罠**: chaotic のプリセット `cachyos-lto-znver4` は AVX-512 を使うので Zen 3 では動かない。`mArch = "NATIVE"` は「ビルドしたマシンの CPU」向けになるので T14 から評価・ビルドすると壊れる。使うのは `GENERIC_V3` (Zen 3 の上限)。nixpkgs 全体の `-march` 指定は cache.nixos.org を失い全再ビルドになるので入れない。CachyOS-Settings (github:CachyOS/CachyOS-Settings、nixpkgs/chaotic に無い) の sysctl / udev (I/O スケジューラ・SATA ALPM・遅いディスクの writeback 上限) / THP tmpfiles / watchdog blacklist / ntsync / pci-latency / NOFILE を desktop の host に手で移植済み。省電力側の 71-nvidia.rules (GPU runtime PM) と、情報漏えいリスクのある `NVreg_InitializeSystemMemoryAllocations=0` は意図的に不採用。scx-loader は `default_mode = "Gaming"` (lavd `--performance`)。**罠**: host ファイルの `boot.kernelParams` / `boot.blacklistedKernelModules` を同じ attrset 内に 2 回書くと duplicate attribute で評価が落ちる (追記時は既存リストに足す)
- **罠 (nvidia-persistenced)**: SIGTERM を受けると後始末 (`svc_unregister` → persistence mode 解除) で固まり、毎シャットダウン 90 秒の stop-sigterm タイムアウトまで残っていた (ログは `Received signal 15` の後に verbose の `Socket closed.` が出ない。615.78.08、2026-11-16)。host で `KillSignal = "SIGKILL"` + `TimeoutStopSec = "5s"` にして後始末を飛ばしている (runtime dir は ExecStopPost が消す)
- spring-b550m-pro4 のモニタ (IOD LCD-AD221X) は EDID の preferred が 1280x1024 (最大 1680x1050) のため、fbcon (起動ログ・TTY) は放っておくと 1280x1024 になる。host の kernelParams `video=HDMI-A-1:1680x1050@60` + Limine の `resolution` / `style.interface.resolution = "1680x1050"` で対処 (2026-11-16 に systemd-boot → Limine。sdc の Windows は `extraEntries` で ESP の PARTUUID を guid() 指定してチェーンロード) (Niri は config.nix で mode 指定済み)。GDM (Mutter) は `video=` を見ず preferred を選ぶので、host の `environment.etc."xdg/monitors.xml"` (Mutter のシステム既定。vendor=IOD / product / serial は EDID と一致、rate は ±0.001 で一致が必要) で 1680x1050 を指定。モニタ / 端子を変えたらコネクタ名と解像度を見直す (2026-11-16)
- spring-b550m-pro4（旧 GTX 1080 単GPU 時代の記録。3080 でも simpledrm 無効化は残している）: simplefb が card0 に残り nvidia が card1 になる二重DRM構成だと、Niri が無出力側に張り付いて GDM ログイン後に真っ暗になる（Mutter は boot_vga を選ぶので GDM 自体は無事）。host 側で simpledrm を無効化する（kernelParams の `initcall_blacklist=simpledrm_platform_driver_init` + `boot.blacklistedKernelModules`。コンソールは nvidia-drm fbdev が担う。2026-10-12）

## デスクトップ周のクセ

- WM は **Niri + Noctalia**（Hyprland からの移行済み。`home/hypr/` は削除済み）
- Niri 設定は `home/niri/config.nix` で **KDL DSL**（`inputs.niri.lib.kdl` の `node`/`plain`/`leaf`/`flag`）から生成する。DSL 関数の使い分けを間違えると KDL パースエラー:
  - 引数+子ノード → `node`、子のみ → `plain`、値のみ → `leaf`、空ノード → `flag`（例: `(flag "natural-scroll")` であって `(leaf "natural-scroll" true)` ではない）
- Noctalia の declarative 設定は `home/noctalia/settings.nix`（`pkgs.formats.toml` で TOML 化）。設定アプリの変更はランタイム側 `~/.local/state/noctalia/settings.toml` に書かれ、Nix には自動で入らない → declarative に落とすときは noctalia-sync skill を使う。反映は `systemctl --user restart noctalia.service`
- `programs.waybar.enable = lib.mkForce false`（home/niri/config.nix）: Noctalia 側のバーを使うため waybar は意図的に無効。`modules/perf-mode.nix` 内の `pkill -RTMIN+9 waybar` は Hyprland 時代の名残で実質 no-op
- `modules/system.nix` の `disabledModules = [ "programs/wayland/noctalia.nix" ]` は nixpkgs 内蔵版を無効化して flake input 版を使うため。外さない
- **罠**: GDM 50 の `gdm-wayland-session` は .desktop の `Exec=niri-session` を PATH で解決するが、`display-manager.service` の PATH には gnome-session しか入らない。`services.displayManager.sessionPackages`（XDG_DATA_DIRS）だけでは足りず、全ログインが `Unable to run session` → `Session never registered` で即落ちする（2026-10-12 実測）。`modules/niri.nix` で `systemd.services.display-manager.path = [ config.programs.niri.package ]` を足すこと。さらに `services.displayManager.defaultSession` 未設定だと存在しない gnome-session を起動しようとして同じ症状になる（GNOME 本体未導入のため user 側 PATH に無い）ため `defaultSession = "niri"` も必須。PATH 追加だけでは直らない

## モジュール・設定の罠

- **GDM グリーターの背景**: `modules/gnome.nix` の overlay で `pkgs.gnome-shell` を `hosts/spring-t14-gen6/gdm-bg.nix`（`overrideAttrs` の `postInstall` で gnome-shell-theme.gresource を再パッケージ）に差し替え、`#lockDialogGroup` に `assets/boot-wallpaper.png` を敷いている。GDM 50.x の loginDialog は画像レイヤーを持たず、背景は gnome-shell テーマ CSS の `#lockDialogGroup` 単色がそのまま出る。画像差し替えは assets/boot-wallpaper.png を挿し替えるだけ。**必殺**: 別 out へ `cp -r` するだけの runCommand では効かない（libshell-18.so がビルド時の datadir と unit の ExecStart が元 store パスを指し続ける。gen376 実測）。overrideAttrs で自 $out に作る必要がある。gnome-shell / GDM の更新で `#lockDialogGroup` ルールの記述が変わると sed の注入が外れて失敗する（build 時に気付く）
  - **ぼかし・減光は CSS では不可**（背景画像は `background-image` で、StThemeNode にフィルタが無い）→ 同じ `gdm-bg.nix` の `postInstall` で ImageMagick により build 時に焼き込む（`blurSigma` / `darkenPercent` の 2 定数が調整点。`-strip` で PNG の date チャンクを落として再現性を確保）。実行時コストはゼロで gresource には加工済み PNG だけが載る
- `modules/gnome.nix` は**名前に反して GNOME を有効化しない**。GDM + gnome-keyring + GVfs の有効化と GDM 背景 overlay が本体（gnome-keyring はかつて mkForce false だったが有効化に転換済み）
- **罠**: `chaotic.mesa-git.enable = true` は `hardware.graphics` 一式を `mkForce` で上書きするため、nvidia モジュールの GL/EGL/GBM 配線（`extraPackages` の nvidia ドライバ）まで消えて `/run/opengl-driver` が Mesa のみになる。Niri (Smithay) は software renderer を使わないため `driver (null)` → `no allocator` で renderer を作れず、ログインは成功するのに無出力で真っ黒になる（2026-10-12 実測、GTX 1080 機）。mesa-git が要るのは Lunar Lake 機 (t14) だけ。NVIDIA 単GPU機 (spring-b550m-pro4) では無効化すること。自前の `extraPackages = [ nvidiaPkg ]` を足しても mkForce の前では無力（リスト結合ではなく上書きで消える）
- `modules/virtualisation.nix`（libvirt / virt-manager / looking-glass / vfio / vm-curator 一式）は 2026-11-10 に削除済み。FileZilla / Transmission / AnyDesk / podman-desktop も同日削除（使用頻度調査で未使用のため）。復活させる場合は kernelModules に `vfio_virqfd` を入れない（kernel 6.x で vfio 本体に統合済みでモジュールが無く、毎起動 `Failed to find module` が出る）
- ボリューム削減の設定（2026-10 追加）: `/nix` と `/home` に btrfs `compress=zstd,noatime`（`hosts/spring-t14-gen6/default.nix`。反映は reboot か `mount -o remount /nix /home`）、`documentation.doc.enable = false`（HTML マニュアル + `nixos-help` を削除、man は残す）、`environment.defaultPackages` から perl を除外、`nix.settings.auto-optimise-store = true`。既存 store を hardlink 最適化するには `sudo nix store optimise`（自動では新規追加分のみ）。`services.speechd.enable = false`（graphical-desktop の mkDefault で入る画面読み上げ。画面読み上げの Orca は不使用なので不要で mbrola voices 含め約 0.7GB 削減。AI コーディング IDE の Orca とは別物）。`/tmp` の Android ROM 残骸（system.new.dat 等）は都度捨てる（9/27 分で約 9GB。10 月分は現役の可能性あり温存）
- 2026-11-15 の軽量化 (system closure 18.75GB → 13.95GB): ghidra / wine / bottles / teams-for-linux / gimp を削除、`modules/smb.nix` は cifs-utils のみ (smbclient が要る時は `nix shell nixpkgs#samba`)、`chaotic.mesa-git.fallbackSpecialisation = false` (既定 true で安定版 Mesa の specialisation "stable-mesa" を約 0.6GB 抱える)。closure の内訳は `nix path-info -rs <toplevel> | sort -k2 -n` → 大物を `nix why-depends <toplevel> <path>` で辿る。未対応の参照漏れ: niri バイナリが bindgen 由来の gcc include パス文字列で gcc (294MB) を、gimp 経由の suitesparse が gfortran を実行時参照していた (gcc は nvim の extraPackages でも入るので niri 側だけ直しても減らない)
- **`system.disableInstallerTools = true` にしてはいけない**: `nixos-install`/`nixos-generate-config`/`nixos-option` だけでなく `nixos-rebuild`(-ng) 本体も system path から消え、`sudo nixos-rebuild switch` が `command not found` になる（2026-10-05 に実際に踏んだ。復旧は前世代の `sw/bin/nixos-rebuild` を絶対パスで叩く）
- flake の `specialArgs` / `extraSpecialArgs` で `username` と `inputs` が全モジュールに注入される。モジュール引数で `{ username, ... }` / `{ inputs, ... }` を取れるのが前提
- `allowUnfree` / `permittedInsecurePackages = [ "electron-38.8.4" ]` は `nixpkgs-config.nix` に一元化済み。flake の `mkPkgs`（standalone HM 用 pkgs）と `modules/system.nix` の `nixpkgs.config`（NixOS グローバル pkgs）が同じファイルを import している。変えるのはこの 1 ファイルだけで良い
- flake.nix のデスクトップホストは `mkDesktopHost "<host>"` 1 行で定義する（共通の flake モジュール・HM 組み込み・noctalia system 設定はここ）。新ホストは hosts/<host> を作って 1 行足すだけ
- `mkHomeModules`（NixOS 経由）と `mkPortableHomeModules`（standalone HM）の 2 系統の home 構成がある。`home/` 配下のモジュールは両方から拾われるので、NixOS 専用依存（noctalia input 等）を portable 側で参照しない
- ブランチ `portable-hm` は非 NixOS（macOS 含む）向け home-manager 専用。main にマージする前提で分離されている
- Tor Browser は nixpkgs の `tor-browser` を `users/spring/home.nix` の `home.packages` に直書き（NixOS/HM 双方に専用モジュールは無い）。`meta.platforms` が i686/x86_64-linux のみなので **portable 側 (Darwin) には置けない**。バンドルに tor 本体を含むため `services.tor` は不要。ライセンスは MPL-2.0 等で free（allowUnfree 不要）
- `modules/perf-mode.nix`: VR 専用だった手動トグル (perf-toggle / perf-apply / perf-status-icon、NOPASSWD sudo rule、waybar widget) は 2026-10-17 に削除済み。残っているのは ppd 追随の `power-tune` (EPP=power-saver 時だけ balance_performance に補正 + hwp_dynamic_boost) とその systemd トリガのみ。プロファイル変更は `powerprofilesctl set` を直接叩く (home/shell の highperf/balanced/power エイリアス)。`perf-apply balanced` は iGPU 下限を既定の rpe に戻すだけで rpn(100MHz) まで下げない（DVFS の立ち上がりが間に合わずカクつくため）
- 固有機能: fprintd（`modules/fprintd.nix`、t14 のみ。TOD goodix ドライバ + hid-multitouch unbind udev ルール）、NextDNS DoT、Syncthing で `~/Passwords`（KeePassXC）同期。`run-vm` input は 2026-10-17 に削除済み。VRChat 一式は同日いったん削除したが、**2026-11-16 に spring-b550m-pro4 (RTX 3080) 専用で復活**: flake input `nixos-vrchat` (`nixosModules.default` を `modules/vrchat.nix` が import) + `modules/vrchat.nix` (`programs.vrchat-quest`: WiVRn + xrizer + GameMode、`gpu.vendor = "nvidia"`、GE-Proton に加えて `proton-rtsp-bin`、VRCX) + `modules/unity.nix` (2026-11-16 に作り直し: nixos-vrchat の `programs.vrchat-unity` は使わず、nixpkgs `unityhub` 自身の FHS (`unityhub.fhsEnv`、`override { extraLibs }` で CJK フォント + ncurses5) 1 枚で Hub / ALCOM / エディタを動かす。`unity-editor` は ProjectVersion.txt でバージョン選択、Android は Nix 製 SDK ではなく Hub モジュール (`unity install` = `unityhub --headless install ... --module android --module windows-mono --childModules`) で External Tools は既定の Installed with Unity のまま。旧構成は二重 FHS + /etc/unity-android 手動指定だった)。t14 では import しない。**罠**: nixpkgs の wivrn は既定で NVENC 無しビルド (`cudaSupport = config.cudaSupport`)。encoder を nvenc に固定するなら `services.wivrn.package = pkgs.wivrn.override { cudaSupport = true; }` が必須 (CUDA ツールキットは引かず軽いローカルビルド)。`performanceMode` は Intel 向け処理込みなので使わず governor は host 側で固定。シームレス化: `openvr.autoConfigure = false` (openvrpaths.vrpath は WiVRn が接続中だけ自前の xrizer/OpenComposite に向ける。モジュールの静的書き込みと二重管理にするとダッシュボードでの OpenComposite 切替がログインで戻される)、`wivrn.autoLaunch = pkgs.wayvr` (接続時に WayVR 自動起動。VRChat は WiVRn のヘッドセット内ランチャーの Steam 一覧から起動できる)。2026-11-16 時点で nixpkgs の wivrn 26.9 / xrizer 0.6 / wayvr 26.8 / GE-Proton11-12 は上流最新相当。nixos-vrchat 本体 (2026-06) の README は古い前提 (vrpath 自前生成等) が残っている
- **バイナリ直接実行** (両デスクトップ、2026-11-16): `modules/nix-ld.nix` で `programs.nix-ld` (汎用ローダ + GUI/GPU/音声/fuse2 等のライブラリ一式) と `services.envfs` (`#!/bin/bash` 等の解決) を有効化。ダウンロードしたバイナリ・AppImage・Unity Editor を FHS ラッパー無しで起動できる。`error while loading shared libraries` が出たら `libraries` に足す。nix-ld の一覧に無いライブラリは **nix-alien** (flake input `nix-alien`、構築済み nix-index-database 同梱) で実行時に解決: `nix-alien ./app` (不足 .so を nix-index で nixpkgs パッケージに解決して FHS で実行、`~/.cache/nix-alien` にキャッシュ) / `nix-alien-ld ./app` (nix-ld 経由) / `nix-alien-find-libs ./app` (解決結果だけ表示)。同じ DB の comma (`, <cmd>`) も導入。DB は flake.lock の nix-alien 更新で新しくなる。**zsh では `./binary` で自動**: home/shell の Enter ウィジェット (`nix-alien-accept-line`、`nix-alien-ld` があるホストだけ定義) が、パス指定の Nix ストア外 ELF で `LD_LIBRARY_PATH=$NIX_LD_LIBRARY_PATH ldd` に not found が出る時だけ `nix-alien-ld <bin> -- <args>` に書き換える。accept-line は上書きせず別ウィジェットから `zle accept-line` を呼ぶ (autosuggestions / FSH のラップを壊さないため)。ファイラ等 zsh 外からの起動は nix-ld のみ
- **罠**: btrfs 上の swapfile は `swapDevices` の `size` 指定（NixOS 自動作成）に頼れない。sparse/nocow 未設定で作られるため `swapon` が `Invalid argument` で死ぬ。正解は `/swap` を別 subvolume に切り `btrfs filesystem mkswapfile` で手作りし、`swapDevices = [ { device = "/swap/swapfile"; } ]` と device のみ宣言する（`size = null` だと NixOS はファイルに触らず swapon のみ。eval で確認済み）。zswap は backing disk swap が無いと働かないため zram との併用は二重圧縮になる（spring-b550m-pro4 は zram 無効化 + 16G swapfile + `zswap.*` kernelParams。2026-10-12）

## 電源プロファイル (power-profiles-daemon) 周

- ホストは T14 Gen6 / Core Ultra 5 228V（Lunar Lake）。intel_pstate active + HWP、iGPU は **xe** ドライバ（`/sys/class/drm/card0/device/tile*/gt*/freq0` に min_freq 等）
- 実測（P-core 固定・同一ワークロード）: 持続時間 performance 248ms / balance_performance 264ms / **power 693ms**、3秒アイドル後の初動 34ms / 60ms / (もっと遅い)。体感速度も初動のもたつき（=「ワンテンポ遅れる」）もほぼ EPP で決まる
- ppd の割り当て: performance→EPP=performance + platform=performance、balanced→balance_power(バッテリ)/balance_performance(AC) + balanced、power-saver→**EPP=power** + platform=**low-power**（PL1 が 37W→10W。time window は 28 秒なのでバーストは効く）
- **`/sys/firmware/acpi/platform_profile` を外部から書いてはいけない**: ppd が GFileMonitor で監視しており「ドライバが自力で切り替えた」と解釈して ActiveProfile を追随させる（power-saver が balanced に化ける）。EPP は監視されていないので上書き可。プロファイル変更は `powerprofilesctl set` に一本化（旧 `perf-apply` は governor / iGPU クロックのみを書き、このファイルには触らない設計だった。2026-10-17 削除）
- ppd は EPP を「プロファイル変更 / AC・バッテリ切替 / レジューム」の 3 契機で書き戻す。`modules/perf-mode.nix` の `power-tune` は同じ 3 契機（state.ini の path unit・AC の udev uevent・suspend.target）で再適用する。state.ini は atomic rename なので watch はディレクトリ単位にする
- **AC 抜き差しのレース**: ppd の EPP 書き戻しは UPower 経由で非同期に少し遅れて来るため、udev 契機の即時 1 回では負ける（実測: 2026-10-05 12:36:23 に再適用した直後に ppd が EPP=power を書き戻した）。そのため AC / レジュームは `power-tune-delayed`（1,2,4,8 秒後に複数回再適用、冪等）経由で叩く。プロファイル変更は ppd が state.ini を書く前に EPP を書くので即時 1 回で勝てる
- `hwp_dynamic_boost=1`（power-tune が設定）: I/O 待ち復帰直後だけ最低 P-state を上げる HWP 機能。低電力時の初動もたつきを消す
- power-tune は power-saver の EPP を `balance_performance` へ書き戻す（ppd 既定の `power` は持続/初動とも 2〜3 倍遅い）。PL1=10W は温存するので持続消費の上限は ppd のまま。さらにキビキビさせたい時は `balance_performance` → `performance`、省電力を優先するなら `balance_power` にこの 1 箇所だけ変える
  - **罠**: `Type=oneshot` + `wantedBy = [ "multi-user.target" ]` は完了まで target 到達を引き留める。`power-tune` のように ppd 起動前 (ppd 自体が multi-user 到達後) に `powerprofilesctl` を叩くと D-Bus タイムアウト約 50 秒が固まり userspace 68 秒の主因になった (2026-10-06 実測)。起動時トリガは `systemd.paths` / udev / delayed service で足りるなら WantedBy に入れない。`powerprofilesctl` 呼び出しには `timeout 5` を付け、`TimeoutStartSec = "30s"` も付ける
  - fprintd は切断処理で SEGV する (Claim 競合 → transfer timed out → segfault)。SEGV 後の `endpoint stalled` は restart だけでは消えず USB 再列挙が必要なため、`modules/system.nix` に自動復旧を入れている: 睡眠前 stop の `fprintd-presuspend` + 本体 `ExecStartPre` (`fprintd-usb-cycle`。睡眠跨ぎの初回起動だけ unbind/bind、stamp 判定) + `fprintd-recover` (guard 専用。force stamp + restart) + `fprintd-guard`（ジャーナル監視）。センサは USB の Synaptics `06cb:00f9` (autosuspend 無効化の udev あり)。`04F3:3195` はタッチパッド側で無関係
  - **resume 後に fprintd を unit から restart してはいけない** (2026-10-06 23:37:51 実測): noctalia が PrepareForSleep(false) の約 14ms 後に VerifyStart を投げるため正面衝突して NoReply になり同セッション permanent dead。D-Bus activation 待ちで直列化する (呼び出し側は最大 25 秒待つ)。列挙できる ≠ healthy (resume 毎に degraded 化し NoEnrolledPrints になる。restart 無効・unbind/bind のみ有効。00:02/00:11 実測) のため睡眠跨ぎは毎回再列挙。**罠**: 上流 unit は `ProtectSystem=strict` で /sys read-only のため ExecStartPre の unbind/bind には `ReadWritePaths` が要る (無いと黙って死ぬ。00:42:09 実測)。確認は `journalctl -b` と `journalctl --user -u noctalia` (`[fingerprint]` 行) の突き合わせ
  - **指を置かずに `fprintd-verify` を回してはいけない** (2026-10-06 の疑い): `transfer failed` の直後にセンサ USB が自発再列挙し、以後の daemon から enrollment が不可視化した。再登録 + USB unbind/bind で復旧。診断時の素振り verify は避ける
- **顔認証は Gaze** (`github:GunduLabs/gaze` を flake input、上流に NixOS モジュールあり。`services.gaze = { enable = true; gui.enable = true; pam.defaultServices = [ "sudo" "polkit-1" "login" "su" ]; }`)。TickLabVN/biopass は .deb 再パックの自作 flake (`~/biopass`) で試したが、モデル調達が GUI 手動登録のみ・指紋も fprintd 経由で冗長なため不採用 (input から削除済み)。gaze のルールは fprintd より前 (login で gaze 11390 < fprintd 11400 < unix 13100) なので顔が先・指紋は fallback
- **顔が通らない時は再登録 + `security.hybrid_policy = "or"`**: 既定方針は RGB・IR 両方必須で、emitter 未制御の IR (Chicony 04f2:b840) のムラに引きずられ誤拒否する。"or" なら片方 OK。類似度が低い時は明るい場所で `gaze clear-user` → `gaze add-face default` し直す (2026-10-07 実測: 再登録で 99.9%/99.8%)
- **Niri 統合の要は `login` サービス**: Noctalia のロック画面は PAM `login` 経由で認証し (上流 FAQ)、GDM も login サブスタックを取り込む。`login` に gaze を入れればロック画面・GDM とも顔が効く。hyprlock は不要
- **Gaze NPU (Lunar Lake intel_vpu)**: daemon は `/usr/lib/gaze/runtimes/<provider>/libonnxruntime.so` + `library-path` を見て LD_LIBRARY_PATH 付き自己 re-exec する。`/usr` 不変のため tmpfiles (`d` + `L+`) で symlink を張る (host default.nix)。nixpkgs の onnxruntime は OpenVINO EP 同梱なので vendor ビルド不要。**罠**: EP 解決は vendor lib と同ディレクトリから行われるため `libonnxruntime_providers_openvino.so` (+ `providers_shared`) も同所に置く (無いと `SessionOptionsAppendExecutionProvider_OpenVINO_V2: Failed to load shared library` になる)。SDK 側は `openvino.lib` (NPU plugin 同梱) + `intel-npu-driver` (libze_intel_npu) + `level-zero` (libze_loader)。`/dev/accel/accel0` は world RW で到達性問題なし。失敗時は daemon が CPU フォールバックする
- **罠**: `environment.etc` では `/etc/systemd/system` 以下に置けない。NixOS が生成ディレクトリとして source 管理しており `mkdir ... Permission denied` で etc.drv が死ぬ (2026-10-07 実測)。unit の上書きは `systemd.services."<name>@".serviceConfig` (既定 asDropinIfExists で overrides.conf になる) か `systemd.packages` の drop-in 同梱を使う
- **Noctalia の lockscreen アニメ無効化は `transition = [ ]` (単数形)**。`transitions` (複数形) は黙って無視され既定アニメが残る。復帰時のデスクトップ透けはロック直後サスペンドでのアニメ途中凍結が原因だった (2026-10-07 実測)。キー名の正誤は `nix/.../src/config/schema/config_schema.cpp` で確認する
- **Deskflow クライアント** (`modules/deskflow.nix`、Windows がサーバー): niri は RemoteDesktop portal を持たず、portal-gnome の RemoteDesktop は Mutter D-Bus 依存で動かない。`xdg.portal.config.niri` で RemoteDesktop だけ自前パッケージ `pkgs/virtinput-portal.nix` (NailFec/virtinput-portal、EIS 内蔵 → zwlr_virtual_pointer / zwp_virtual_keyboard、許可ダイアログ無し) に回している。**罠**: niri は zwp_virtual_keyboard の入力をフォーカス中クライアントへ直送するため、Mod 系キーバインドと IME (fcitx5) が効かない。自前パッチ `pkgs/patches/virtinput-portal-uinput-keyboard.patch` でキーボードだけ uinput (libinput 経由 = 物理キーボード扱い) に流している (ポインタは virtual pointer のまま)。/dev/uinput は `modules/deskflow.nix` の 70 番台 udev ルールで uaccess ACL を付与 (`extraRules` の 99-local では uaccess が効かない)。ジャーナルに `keys go through a uinput keyboard` が出れば有効、`falling back` なら /dev/uinput の ACL を確認。上流更新でパッチが当たらなくなったらビルド失敗で気付く。**セキュリティ**: (a) `virtinput-portal-restrict-callers.patch` で CreateSession の送信者が `org.freedesktop.portal.Desktop` の現オーナーか・app_id が `VIRTINPUT_ALLOWED_APP_IDS` (unit の Environment、現在 `org.deskflow.deskflow`) に含まれるかを検査 (拒否はジャーナルに `denied a session`)。(b) `/dev/uinput` は uinput グループ 0660 限定 + virtinput-portal だけ `security.wrappers` の setgid で起動。steam-hardware の 60-steam-input.rules が uinput に uaccess を付けるため 71 番台で `TAG-="uaccess"` している → **Steam Input のコントローラ仮想化は動かない** (2026-11-09 ユーザー判断)。switch 直後は udev 反映前に portal が起動して `falling back` することがある → `udevadm trigger --action=change --sysname-match=uinput` 後に `systemctl --user restart virtinput-portal`。Niri の virtual pointer/keyboard プロトコル自体は全 Wayland クライアントに開いているので同一ユーザーの悪意あるプロセスは防げない点は承知の上。**IME**: Windows サーバー側の MS-IME が Alt+\` の \` を握りつぶし Alt 単打しか届かない (ログ実測) ため、fcitx5 の TriggerKeys に `Alt_L` を追加 + `ModifierOnlyKeyTimeout=500` (`~/.config/fcitx5/config` はランタイム管理で Nix 外)。`xdg-desktop-portal-luminous` 0.1.21 は**使えない**: impl 側 ConnectToEIS のシグネチャが古く (`oa{sv}`、xdp 1.22 は app_id 付き `osa{sv}` で呼ぶ)、`Failed to ConnectToEIS: Signature mismatch` → Deskflow は "entering/leaving computer" のログだけ出て入力が効かない (2026-11-09 実測)。**罠**: `/etc/xdg/xdg-desktop-portal/niri-portals.conf` は niri 同梱の conf を**ファイルごと置き換える**ので、同梱版の既定行 (gnome;gtk / Access・Notification=gtk / Secret=gnome-keyring) を写して持つ必要がある。反映後は `systemctl --user restart xdg-desktop-portal` (2026-11-09)
- 起動高速化 (2026-11-15): sysinit.target を止めていたのは (1) `boot.binfmt.emulatedSystems` の systemd-binfmt (binfmt_misc の automount 要求から mount 開始まで毎回 0.8〜2 秒空く。xe の GT 初期化完了と同時に再開していた) と (2) `boot.kernelModules` の cifs (modules-load で約 0.5 秒)。binfmt は外して aarch64 は nixbuild.net に一本化、cifs は mount 時の自動ロード任せ、ModemManager も無効化 (WWAN なし)。**罠**: emulatedSystems を空にしても空の `/etc/binfmt.d/nixos.conf` が残り systemd-binfmt が automount を踏むので `systemd.services.systemd-binfmt.enable = false` も必要。GDM が `systemd-user-sessions` → `network.target` 経由で NetworkManager の起動完了 (1.3〜2.7 秒) を待っていた件は `modules/gnome.nix` で対処: display-manager の after を mkForce の固定リストにして systemd-user-sessions を外し、/run/nologin を消すだけの `user-sessions-early.service` を前に置いた (drop-in では After= を消せない。自分の after を参照して filter すると無限再帰)。**罠**: この mkForce リストは nixpkgs 側で display-manager の after が増えても追随しないので、更新後は `nix eval .#nixosConfigurations.spring-t14-gen6.config.systemd.services.display-manager.after` を見比べる。fwupd の上流 unit は `Before=display-manager.service` を持つが、起動時には D-Bus activation でしか起きないので待ちにはならない。残る大物は firmware 13.6 秒。調べ方: `systemd-analyze critical-chain` は時刻がずれることがあるので `journalctl -b -o short-monotonic` で systemd[1] の Starting/Finished を並べる
- PCI ランタイム PM: `hosts/spring-t14-gen6` の udev で全 PCI デバイスを `power/control=auto` (実測 7.3〜7.8W → 7.1W、2026-11-15)。t14 は zram なので `zswap.enabled=0` (CachyOS 既定の zswap と二重圧縮になるため)。起動の最大要因は firmware 13.7s (BIOS 最新、Nix 側では削れない) で、userspace は 5.4s
- Niri の `blur passes` は 1（3 pass は GPU 負荷が約 3 倍になり、power-saver の PL1=10W 下でカクつく）
- Niri の `output "eDP-1"` に `variable-refresh-rate`（引数なし=常時有効）。パネルは VRR 対応で、vblank 待ちから解放され遅延・ジャダーが減る。ちらつく場合はこの 1 行を外す
  - VRR の確認手段（i915/xe 側に専用 debugfs は無いが、**DRM core** が connector ごとに `vrr_range` を作る）: `sudo cat /sys/kernel/debug/dri/0/eDP-1/vrr_range`（=EDID の範囲、この機体は 40–60Hz）、`drm_info | grep VRR_ENABLED`（=1 で有効）、PSR 排他（VRR 有効中は PSR が必ず off / `sudo cat /sys/kernel/debug/dri/0/eDP-1/i915_psr_status`）。`niri msg output eDP-1 vrr on|off [--on-demand]` で一時的に A/B できる（config には保存されない）。`i915_` 接頭辞は i915/xe 共有の display コード由来で、GPU ドライバは xe
  - 検証ツール **`scripts/vrr-check.c`**（単一 C ファイル・依存なし・read-only）: `cc -O2 -o vrr-check vrr-check.c` で実行ファイル 1 個。vrr_capable / VRR_ENABLED / EDID レンジ / vblank 周期の実測（基準周期より 10% 以上長い周期が出たら adaptive sync 動作中。VRR off のぶれは ±0.1%）を出す。`-n` 計測スキップ / `-v` プロパティ dump。distrobox の Ubuntu 24.04 で動作確認済み（コンテナ内は `podman exec --user 1000`。container root は uid/gid 未マップで /dev/dri/card0 が EPERM になる）

## zsh 起動速度

- compinit の呼び出し元は `home/shell/default.nix` の `completionInit` **だけ**。NixOS 側は `modules/system.nix` の `programs.zsh.enableGlobalCompInit = false` で `/etc/zshrc` の compinit を止めている（戻すと起動に +0.4 秒、二重 compinit になる）
- **罠**: `[[ -n $var(#qN.mh+24) ]]` は `[[ ]]` 内では glob 展開されず**常に真**。そのため毎回フル compinit（= ダンプ全走査、起動 +0.6 秒）になっていた。glob qualifier は `zcompdump_stale=( $HOME/.zcompdump(N.mh+24) )` のように `[[ ]]` の外で展開する
- **罠**: compinit は関数集合が変わらないとダンプを**書き直さない**ので `.zcompdump` の mtime が古いまま残り、24h 判定が永遠に真 = 毎回フル compinit (compaudit 込み) になる (2026-11-14 実測: 10/18 から未更新)。フル compinit の後に `touch` している。ダンプは `zcompile` でバックグラウンド .zwc 化
- **罠**: `programs.carapace` は init に store のフルパスを埋めるだけで carapace を PATH に入れないが、補完関数は `carapace` をコマンド名で呼ぶ。`home.packages` の carapace は重複に見えても消さない
- zsh-autosuggestions 0.7.1 は zsh>=5.0.8 で `ZSH_AUTOSUGGEST_USE_ASYNC` を自動で立てる（値は空）ので書かなくてよい
- 起動時の fork を潰している (2026-11-15、`zsh -i -c exit` 48ms → 34ms): carapace / direnv / zoxide の `enableZshIntegration` は false にして、`home/shell` の `mkZshInit` が build 時に生成した init を source する。fast-syntax-highlighting は `FAST_WORK_DIR` 事前指定 (mkdir fork 回避) + `$(uname -a)` → `$OSTYPE` パッチ、pure は `who -m` フォールバックを切るパッチ、promptinit は通さず `prompt_pure_setup` を直接呼ぶ。計測は `hyperfine -N 'zsh -i -c exit'`、内訳は .zshrc のコピーに `EPOCHREALTIME` の差分 print を挟むと早い (zprof は外部コマンドの fork を数えない)
- **罠**: `zsh-fast-syntax-highlighting` の installPhase は `runHook postInstall` を呼ばないので、`postInstall` のパッチは黙って無視される (`--replace-fail` でも落ちない)。`postPatch` で当てる
- **罠**: 検証で HM 管理の dotfile リンク（`~/.zshrc` 等）を一時的に差し替えたあと戻すときは `readlink -f` を使わない。store の実体へ直接張り直すと HM activation が `Existing file ... would be clobbered` で失敗する。`readlink`（= `.../home-manager-files/.zshrc` 形式）で復元する

## nvim (nixvim)

- `home/nvim/default.nix` が唯一の nvim 設定（flake input `nixvim` の HM モジュール）。`~/.config/nvim/init.lua` は HM が生成する symlink（`programs.nixvim.nixpkgs.*` 以外はすべて nixvim の `plugins.*` で書く。`extraPlugins`/`extraConfigLua` は原則使わない）
- **tree-sitter は nvim-treesitter を使わない**（nvim 0.12 で core に統合、本家は archived）。parser は `nvim-treesitter-parsers.<lang>`、queries は `nvim-treesitter.queries.<lang>` を `extraPlugins` に入れて Nix 固定し、`:TSInstall` 等が必要な言語だけ `tree-sitter-manager.nvim`（`buildVimPlugin` + `fetchFromGitHub` で固定）で実行時導入する。manager には `assume_installed` で Nix 固定言語を渡す（二重管理防止）
  - **罠**: core には tree-sitter の `indentexpr` が無い（`vim.treesitter.indentexpr` は存在しない）。nvim-treesitter を外すと TS ベースのインデントは失われ、Vim の filetype indent にフォールバックする
  - manager が parser を clone/ビルドできるよう `extraPackages = [ git gcc tree-sitter ]` を nvim の PATH に追加している
- **LSP**: `plugins.lsp.servers.{nixd,lua_ls}.enable`
  - **罠**: `plugins.lsp.servers.<name>.settings` は nixvim がルートキー（lua_ls → `Lua = {}`、nixd → `nixd = {}`）で包む。`settings` 側にそのキーを書くと二重になる（例: `Lua.Lua.runtime`）
  - `plugins.cmp.autoEnableSources = false` にしているので、LSP の補完能力は `plugins.lsp.capabilities` に `cmp_nvim_lsp.default_capabilities()` を明示的に足している（auto-enable 任せだと入らない）
- **罠**: nixvim は `nixpkgs.source` から**独自に pkgs を作る**ため、NixOS 側の `nixpkgs.config`（allowUnfree 等）が引き継がれない。`programs.nixvim.nixpkgs.config = import ../../nixpkgs-config.nix;` を渡さないと `barbar-nvim`（unfree 扱い）で評価が落ちる
- 起動高速化 (2026-11-15、`nvim --headless +qa` 105ms → 45ms): `luaLoader` + `performance.byteCompileLua` + `performance.combinePlugins`、重いプラグイン (telescope / diffview / lazygit / trouble / toggleterm) は `plugins.lz-n` + 各 `lazyLoad.settings.cmd|keys` で遅延。nvim-tree は `nvim <dir>` の netrw 置き換えが要るので遅延させない。スニペットは vim-vsnip をやめて内蔵 `vim.snippet.expand`
- ビルド検証は `nix build --impure --no-link --print-out-paths --expr '(builtins.getFlake "/home/spring/dotfiles").nixosConfigurations.spring-t14-gen6.config.home-manager.users.spring.programs.nixvim.build.package'`。実機確認は `XDG_CONFIG_HOME` に生成 init.lua を置いて headless 起動（`xdg.configFile."nvim/init.lua".source` で store path が取れる）
- nixpkgs は `nixos-unstable-small` だが nvim / HM は 26.11 リリースを使うため、評価ごとに "Nixvim version 26.11 and Nixpkgs version 27.05" / "Home Manager version 26.11 and Nixpkgs version 27.05" の警告が出る。意図的な組み合わせなので `users/spring/home.nix` と `home-portable.nix` で `home.enableNixpkgsReleaseCheck` と `programs.nixvim.version.enableNixpkgsReleaseCheck` を false にして抑制している（警告が戻ったら lock 更新で nixpkgs の版本判定が変わっただけなので、この 2 行を確認する）

## omp (oh-my-pi)

- omp 本体とグローバル設定は `home/omp/default.nix` の `programs.omp` 一点に集約（flake input `omp` = `github:can1357/oh-my-pi` の HM モジュール）
- **`enable = true;` を落とすと omp が PATH から消える**。モジュールは `config = lib.mkIf cfg.enable` で `home.packages` 追加と config 生成 activation の両方を括っているので、`programs.omp.settings` だけ書くと設定もパッケージも無効になる（rebuild 後に `zsh: command not found: omp` になる症状）
- `~/.omp/agent/config.yml` は HM switch のたびに宣言値で**上書き（writable copy、symlink ではない）**される。omp が flock + 原子的 rename で書き換えるため store symlink にできない。TUI `/settings` や `omp config set` の結果は次の switch で消えるので、変えた分は `settings` に落とす
- 非デフォルト設定の抽出（TUI 変更 → Nix 同期）: 空 `PI_CODING_AGENT_DIR` で `omp config list --json` を取ると全キーのデフォルトが得られる。実効値と diff して差分だけを `settings` に書く。デフォルトと同値のキーは書かない（上流の既定変更を受けられるように）
- `models.yml`（カスタム provider/model 定義）と `keybindings.yml` はモジュール非対応で `config.yml` とは別ファイル
- OpenCode Zen無料枠はopencode UA(1.18以降)/Referer/`ses_`形式セッションでないと403。内蔵`opencode-zen`にはOMPがUUID形式の`x-opencode-session`を後付けするためmodels.ymlのheaders上書きでは消せない → 別名カスタムプロバイダ`zenfix`でZenに向けるのが確実 (カスタム側には後付けが入らないことをnc実測)。`modelRoles.default`は`config.yml`側なのでNixの`settings`にも書くこと。Zen認証は`~/.omp/agent/.env`の`OPENCODE_API_KEY` (600) を使用

## 自作 flake input

- `frost-1256/discord-rpc` (ユーザー自身のリポジトリ) は 2026-11-15 に input ごと削除 (`home/discord-rpc` も削除。`run-vm` / `nixos-vrchat` は 2026-10-17 に削除)。同日 Cloudflare WARP (`services.cloudflare-warp`) と rustdesk (rustc + llvm 約 1.7GB を実行時参照していた) も削除
- `noctalia` は cachix ブランチピン、`niri` は sodiboo/niri-flake（overlay + `niri-unstable` パッケージ、cachix 有効）
  - noctalia に local carry パッチあり (`home/noctalia/patches/*.patch`。現在は未適用・dormant): 指紋 VerifyStart の bounded retry (16 x 500ms) + watchdog 再 arm。素は ClaimDevice 時にしか再試行せず resume 直後の NoReply/NoEnrolledPrints/NoSuchDevice で同セッション死亡する。ExecStartPre 方式 (activation 待ち直列化) で解決したため適用していないが、再発時は `programs.noctalia.package.overrideAttrs` で当てる。既存テストの契約 (disconnect で再 arm しない・他人の claim に手を出さない) は保ってある。input 更新でパッチが当たらなくなったらビルド失敗で気付くので中身を見直す
- nixpkgs から `libdisplay-info_0_2` が削除されたが niri-flake がまだ要求するため、`overlays/niri-compat.nix` で現行 `libdisplay-info` を 0.2.0 として見せて互換化している（mkPkgs と modules/niri.nix の両方に適用、niri-flake 側が対応したら削除）。`gpu-screen-recorder` の UI は外部 flake `gsr-ui-nix` がオプション衝突を起こすため削除済み。nixpkgs 内蔵の `programs.gpu-screen-recorder.ui` を使うこと

## コミット・コメントのクセ

- コード内コメントは日本語が主流。既存の日本語コメント・設計意図の説明は保持・踏襲する
- このリポジトリでコミットする際は **`--no-gpg-sign` で署名なし**。リポジトリ側は `commit.gpgsign=true` だが、gpg の PIN プロンプトがエージェントのシェルに出てユーザーが入力できないため
- main のコミットメッセージは「aaaa」「ok stable?」「fix error」等の雑なものが混在。**真似しない**。書くなら `feat(scope):` / `fix:` 形式で日本語説明付き（portable-hm ブランチの流儀）
- flake description は "haru's ..." だがユーザー名/git name は "spring"。どちらに寄せるか迷ったら `spring`

## opencode スキル (~/.config/opencode/skills/)

該当作業では必ずスキルを load してから動く。リポジトリ外にあるので clone してもここには入らない。

- `niri-config` — Niri 設定 (`home/niri/config.nix`) の編集・保守。KDL DSL の規則、最小 diff、UX に効く変更 (レイアウト・アニメーション・操作体系) は承認取り
- `noctalia-config` — Noctalia の declarative 設定 (`home/noctalia/`) の編集・保守。既存パレット再利用・最小 diff 方針
- `noctalia-sync` — 設定アプリが書いたランタイム側 `~/.local/state/noctalia/settings.toml` を settings.nix へ反映する。設定アプリで変更があった・ランタイム設定を declarative に落としたい時に使う
- `nixos-rebuild` — tmux セッション経由のリビルド手順。指紋認証失敗時か明示指示時のみ (上記「ビルド・再構築」参照)
- `agent-workflow` — 非自明タスクをサブエージェントへ委譲して実装するワークフロー

## Tor

- システム側の tor daemon は `modules/tor.nix`（`services.tor.enable` + `client.enable`、spring-t14-gen6 のみ import）。SOCKS5 は `127.0.0.1:9050`。Tor Browser 同梱 tor とは独立
- **罠**: 現行 nixpkgs の tor モジュールは socks 系オプションが `services.tor.settings.SOCKSPort`（client ロール時は `client.socksListenAddress` から自動生成）へ移行済み。`client.socksPort` / `client.dns.isolationOptions` 等は `mkRemovedOptionModule` になっており、`services.tor` サブツリー全体を nix eval で JSON dump すると（未定義でも apply が throw するため）エラーになる。検証は個別属性で行う
- クライアント用途では `SOCKSPort` に `IsolateDestAddr` が付く。DNS はプロキシ側で解決させる（`curl --socks5-hostname 127.0.0.1:9050 ...`）。2026-10-18 実測: bootstrap 100% → `check.torproject.org/api/ip` が `IsTor:true`

## SSH サーバー

- `modules/sshd.nix`（spring-t14-gen6 のみ import）でパスワード認証の sshd を有効化。`PasswordAuthentication = true` / `KbdInteractiveAuthentication = false` / `PermitRootLogin = no`、`openFirewall = true`（TCP 22）
- **`startWhenNeeded = false` を維持すること**: socket activation だと `systemctl stop sshd` しても sshd.socket が 22 番を listen し続け「off」にならない
- オン/オフは home/shell の `ssh-on` / `ssh-off` / `ssh-toggle` / `ssh-status`。`security.sudo.extraRules` で `systemctl start|stop|restart sshd` のみ NOPASSWD（汎用 systemctl は許可しない）。ルールを増やす時は `modules/sshd.nix` の verb リストに足す
- パスワードは Nix 管理外（`users.mutableUsers` 既定 true）。未設定ならログイン不可なので `passwd` で設定する

## その他

- Orca (AI コーディング IDE / CLI、`github:stablyai/orca`) は llm-agents.nix の `packages.orca` を `users/spring/home.nix` の `home.packages` から入れている (`orca-ide` と `orca` が両方入る)。画面読み上げの Orca とは無関係。computer use には AT-SPI セッションバスが必要で `modules/system.nix` の `services.gnome.at-spi2-core.enable = true` が必須 (上流 README。有効化後は再ログイン)。speechd は要らない
- `.codex` は中身 0 バイトの残骸（既に削除済み）。`.gitignore` には `old-dots/` と `flake-lock.nix` がある
- i18n は `en_US.UTF-8` ベース + `extraLocaleSettings` で ja_JP を個別指定（fcitx5 + Sweet IME 入力。`sweet-ime` flake input の fcitx5 アドオン、`home/fcitx5`）。sweet-ime は CI ビルドを `https://sweet-ime.cachix.org`（鍵 `sweet-ime.cachix.org-1:KrnImhtgcdSD1qlYusdBprFJWl/AsgL24H+QUwDZbIY=`）に置いているので、`flake.nix` の `nixConfig` と `modules/system.nix` の `nix.settings` の両方に入れている (上流 README どおり。片方だけだと install 時 / 実行時でソースビルドになる)
- **罠 (fcitx5)**: HM の `i18n.inputMethod.fcitx5.settings` は既定で `~/.config/fcitx5` を丸ごと store への symlink にする (`xdg.configFile.fcitx5`)。fcitx5 は実行時に cached_layouts を書き、終了時に config を書き戻すので、symlink が実ファイルに化けて次の rebuild が clobber エラーになる。spring-b550m-pro4 の host で `home-manager.users.${username}.xdg.configFile.fcitx5 = { recursive = true; force = true; }` (宣言ファイルだけ個別リンク + 書き戻しを上書き)。t14 で同じ症状が出たら同じ 2 行を足す (2026-11-16)

## 2026-12-25 の復元 (世代 490 → リポジトリ)

- 未 push のまま `~/dotfiles` を clone し直して 12 月分の変更が失われたため、稼働中の世代 490 から書き戻した。`toplevel.drvPath` が `nix-store -q --deriver /run/current-system` と完全一致することを確認済み。コメントと t14 以外のホスト固有の変更は復元できていない
- 復元の手がかり: 設定の中身は `.drv` の env、flake input の rev は `~/.cache/nix/fetcher-cache-v1.sqlite` (Lix) に残る
- ターミナルは odango (`home/odango`)、nix 本体は Lix + iets (`modules/system.nix` の `iets.classic`)。`home/wezterm` と `home/omp` はどこからも import していない (omp は flake input も削除済み。戻すなら input 宣言・モジュール・import をまとめて戻す)
- **罠**: `droidspaces` は 2026-12-16 の `0595f961` で flake.nix が無くなっており、`nix flake update` で上げると lock 更新が落ちる。`77e63323` のまま据え置き
- `home.packages` の並び順は import の順番と場所で変わり、drv のハッシュも変わる (中身は同じ)

## nix 信任 (trusted-users)

- **罠**: `nixConfig`（flake 直下の `extra-*`）を使うにはユーザーが trusted-user である必要がある。`trusted-users` 未指定（既定 `root`）だと、flake 利用のたびに extra-substituters / extra-trusted-public-keys の y/N プロンプトが出続け、さらにクライアント側から restricted 設定（`trusted-public-keys` 等）を渡すと `ignoring the client-specified setting ... not a trusted user` で無視される（2026-10-17 実測）。`modules/system.nix` の `nix.settings.trusted-users = [ username ]` で解決済み。`spring` を trusted にすると flake の nixConfig は確認なしで自動適用される（初回 prompt の "permanently mark" は `~/.local/share/nix/trusted-settings.json` に保存される派であり、trusted-users 化後は出ない）

## WezTerm

- **罠**: `programs.wezterm.settings.font.font` の生テーブルでは `is_fallback` / `is_synthetic` が**必須**（既定値っぽいが省略すると `missing field is_fallback` で設定全体が読めなくなる。2026-11-14 実測）。設定変更後は `wezterm --config-file <生成 lua> ls-fonts 2>&1 | grep ERROR` で読み込み検証する
- 太字は**合成ボールド**: build 時に fonttools (ttx) で HackGen Console NF Regular の name テーブルだけ書き換えた "HackGen Console NF Synth" を作り (`hackgenSynth`)、`font_dirs` で WezTerm にだけ見せ、`font_rules` で weight=Bold を要求する。Bold 体が無いので WezTerm が Regular から合成する (ls-fonts に `Will synthesize bold`)。理由: HackGen Bold の日本語 (源柔ゴシック Bold) は 12.5pt で「鬱」「議」等が塗りつぶされて潰れる (Claude Code の **strong** で発覚、2026-11-16)。不採用案: Noto Sans Mono CJK JP Bold (潰れないが地の文と書体がずれて浮く、とユーザー判断)、Hack Nerd Font + `scale = 0.83` (字高が縮む)。**罠**: Noto CJK に Italic 体は無く `style = "Italic"` を要求すると別フォントに化けて字の大きさがバラバラになる。見た目の検証は `wezterm --config-file <lua> start --always-new-process -- <printf するスクリプト>` を出して `grim -s 2 -g "x,y wxh"` で拡大キャプチャすると早い
- **罠 (fcitx5 二重起動)**: fcitx5 パッケージ同梱の `/etc/xdg/autostart/org.fcitx.Fcitx5.desktop` が systemd-xdg-autostart-generator で `app-org.fcitx.Fcitx5@autostart` になり、HM の `fcitx5-daemon.service` と毎ログイン同時に起動していた (負けた側は `Unable to request dbus name` で終了するが、その前に両方が Wayland の input-method を bind するので IME / 文字入力が起動ごとに不安定になる)。`home/fcitx5` で `~/.config/autostart/org.fcitx.Fcitx5.desktop` に `Hidden=true` を置いて止めている (2026-11-16)
- **WezTerm の WebGpu フロントエンドは NVIDIA で不安定** (RTX 3080 + 615.x で wezterm-gui が NULL 呼び出しの SEGV)。spring-b550m-pro4 の host で `front_end = lib.mkForce "OpenGL"`。WebGpu は t14 (Intel Xe) だけ
- `security.rtkit.enable = true` (modules/system.nix)。無いと PipeWire / WirePlumber / portal が毎回 `RTKit error: ServiceUnknown` で RT 優先度なしになる。`services.pipewire.jack.enable` は deprecated (JACK ライブラリを全プロセスの LD_LIBRARY_PATH に入れる) なので外した。JACK アプリは `nix shell nixpkgs#pipewire.jack -c pw-jack <app>` (pw-jack は system path に無い)
- Vesktop の「起動時に開く」は `~/.config/autostart/vesktop.desktop` に**素の electron の store パス**を書き込むため、ラッパーを通らず毎起動 SIGILL で落ちる。`Exec=vesktop` に手で直してある (Vesktop 側で autostart を切り替えると再発する)
