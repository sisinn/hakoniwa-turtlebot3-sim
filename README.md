# hakoniwa-turtlebot3-sim

箱庭で、MuJoCoとGodotを使ってTurtleBot3を動かす

物理計算はMuJoCo、3D表示はGodotが受け持ち、箱庭がデータの受け渡しと時刻の同期をする。
すべてDocker（Ubuntu 26.04）上で動かす。ROS 2は使わない。

- 決まったコース（四角）の自動走行と、Joypadやキーボードでの手動の操作ができる
- Nav2の例と同じワールド（`tb3_sandbox`、壁で囲まれた柱のある広場）を走り、LiDARの測った点をGodotに表示する
- 画面もGPUもない環境でも、動くことを確認できる
- 箱庭の部品はソースからビルドするので、直しながら試せる

## 必要なもの

- Linux（x86_64）
- Docker Engine と Docker Compose
- [uv](https://docs.astral.sh/uv/)（ソースの取得に `uvx` を使う）
- 空き容量 約4GB
- 画面を使う場合：X11のデスクトップ（WaylandのデスクトップではXwayland）
- GPUで描画する場合：Mesaで動くAMDまたはIntelのGPU

## 準備

```
<作業フォルダ>/
├ hakoniwa-turtlebot3-sim/   このリポジトリ
└ hakoniwa_ws/               setup.sh が作る
   ├ src/<リポジトリ>/        hakoniwa.repos に書かれた版
   ├ src/demo/tb3_demo/      コンテナの中でだけ、このリポジトリの src/tb3_demo/ が見える
   └ build/、install/、log/
```

```bash
cp .env.example .env
```

`.env` の値を、次のコマンドの結果に合わせる。

| 項目 | 確認するコマンド |
|---|---|
| `HOST_UID`、`HOST_GID` | `id -u`、`id -g` |
| `RENDER_GID` | `stat -c %g /dev/dri/renderD128` |
| `COMPOSE_FILE` | 画面がなければ `compose.gui.yaml` を、GPUがなければ `compose.gpu.yaml` を外す |

```bash
./setup.sh                                # ソースを取得する
docker compose build
docker compose up -d
docker compose exec dev hako-build        # ソースをビルドする
```

`hakoniwa_ws` を別の場所に置くときは、`.env` に `HAKONIWA_WS=<絶対パス>` を加えてから `setup.sh` を実行する。

## 実行

```bash
# 動くことを確認する（画面なし）
docker compose exec dev hako-env demo.py check --headless

# 画面に表示して走らせる。コースを3周すると終わる。Ctrl+C で途中で止める
docker compose exec dev hako-env demo.py run

# MuJoCoの画面も表示する
docker compose exec dev hako-env demo.py run --mujoco-viewer

docker compose down                       # 終わったら片付ける
```

Godotの画面では、カメラがロボットを後ろから追う。ピンクの点は、LiDARが測った位置である。

自動走行と手動の操作は、箱庭の時刻に同期している。シミュレーションが実時間より遅いときは、全体がゆっくり動くだけで、コースは変わらない。

`check` は、コースを1周して、ロボットと障害物の位置がMuJoCoとGodotで合っているかなどを判定する。すべて `OK` なら、終了コードは0になる。

- **GPUがないときは、`--mujoco-viewer` を付けない。** シミュレーションが実時間より遅くなる。
- MuJoCoの画面は、はじめは広場の中央を映し、ロボットが見えない。ホイールで引き、中ボタンのドラッグで動かす。
- 画面に `Authorization required` などのエラーが出るときは、PC側で `xhost +si:localuser:$USER` を実行する。
- GPUを使っているかは、`docker compose exec dev glxinfo -B` で分かる。`renderer` が `llvmpipe` ならCPUで描画している。
- うまく動かないときは、`hakoniwa_ws/log/` の `conductor`、`mujoco`、`godot`、`route`、`drive` の `.out` と `.err` を見る。

## 手動で操作する

端末1で、シミュレーションを起動する。`Ctrl+C` で終わる。

```bash
docker compose exec dev hako-env demo.py manual
```

端末2で、操作する。Joypadがあればそれを、なければキーボードを使う。`--keyboard` を付けると、必ずキーボードを使う。

```bash
docker compose exec dev hako-env joy.py
```

| Joypad | キーボード | 動き |
|---|---|---|
| LB（L1）を押しながら左スティック | `u` `i` `o` / `j` `l` / `m` `,` `.` を押し続ける | 最大0.15m/s |
| RB（R1）を押しながら左スティック | Shiftと一緒に押し続ける | 最大0.22m/s |
| ボタンを離す | キーを離す。ほかのキーを押すと、すぐに止まる | 止まる |

- 操作の途中で `joy.py` が強制終了したり、端末を閉じたりしても、0.5秒で指令が0になり、止まる。
- `joy.py` を2つ起動すると、後から起動した方だけが残る。
- **障害物の手前では止まらない。**
- 速度、ボタンの番号は `src/tb3_demo/config/teleop.json` にある。変えたら、起動し直す。

**Joypadを使う準備**：JoypadをPCにつなぎ、`.env` を次のように変えて `docker compose up -d` を実行する。

```bash
COMPOSE_FILE=<今の値>:compose.joy.yaml
JOY_GID=994                    # stat -c %g /dev/input/js0 の結果
# JOY_DEVICE=/dev/input/js1    # js0でないとき
```

`compose.joy.yaml` を加えたままJoypadを外すと、コンテナが起動しない。使わないときは `COMPOSE_FILE` から外す。つなぎ直したときは、`docker compose up -d --force-recreate` を実行する。Incusのコンテナの中で動かしている場合は、先にJoypadをIncusのコンテナに渡す（`ros2-devenv-turtlebot3-nav2` のREADMEを参照）。

手動の操作も、画面も人の操作もなしで確認できる。キーボードとJoypadの入力を模擬して、動くことと、止まることを判定する。

```bash
docker compose exec dev hako-env demo.py check --manual --headless
```

## 変更する

| 変えるもの | 場所 | その後にすること |
|---|---|---|
| 障害物の配置 | `src/tb3_demo/config/world.xml`（MuJoCoとGodotの両方が読む） | なし |
| LiDARの性能 | `src/tb3_demo/config/lidar.json` | なし |
| カメラの距離、点の大きさなどのGodotの画面 | `src/tb3_demo/godot/` | なし |
| ロボットの部品とセンサーの選択 | `src/tb3_demo/config/burger.json` | なし |
| 起動するプログラム | `src/tb3_demo/launch/demo.json` | なし |
| プログラムの間で許す時刻の差と、制御とGodotの刻み | `src/tb3_demo/config/time.json`（[doc/06](doc/06_time-sync.md)） | なし |
| 手動の速度とボタン | `src/tb3_demo/config/teleop.json` | なし |
| 箱庭の部品 | `hakoniwa_ws/src/` | `hako-build`（変えた部分だけビルドされる） |
| 箱庭の部品の版 | `hakoniwa.repos` | 下を参照 |

Godotのエディタも、コンテナの中で使える。

```bash
docker compose exec dev godot --editor --path src/demo/tb3_demo/godot
```

`setup.sh` は、すでにあるリポジトリの版を変えない。版を変えるときは、`hakoniwa_ws/src/` の該当するフォルダを、自分の変更がないことを確かめてから消し、`setup.sh` と `hako-build` を実行する。

## 設計

- [doc/01_feasibility.md](doc/01_feasibility.md)：実現性の検討
- [doc/02_environment.md](doc/02_environment.md)：Docker環境の設計と、確認した範囲
- [doc/03_manual-operation.md](doc/03_manual-operation.md)：手動操作の構成と、確認した範囲
- [doc/04_appearance.md](doc/04_appearance.md)：障害物、カメラ、LiDARの表示の構成と、確認した範囲
- [doc/05_robot-and-world.md](doc/05_robot-and-world.md)：Nav2側との車体とワールドの違いと、揃えた手順
- [doc/06_time-sync.md](doc/06_time-sync.md)：走行の制御を、箱庭の時刻に同期させる構成と、確認した範囲

## ライセンス

[Apache License 2.0](LICENSE)

対象は、このリポジトリのファイルである。他のプロジェクトに由来する部分は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) に示す。取得する箱庭やTurtleBot3のソース、イメージに入るソフトウェアには、それぞれのライセンスが適用される。
