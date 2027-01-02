# hakoniwa-turtlebot3-sim

箱庭で、MuJoCoとGodotを使ってTurtleBot3を動かす

物理計算はMuJoCo、3D表示とLiDARはGodotが受け持つ。MuJoCoはGodotの中に組み込んである（[doc/08](doc/08_mujoco-in-godot.md)）。走行の制御とのデータの受け渡しと時刻の同期は、箱庭がする。
すべてDocker（Ubuntu 26.04）上で動かす。ROS 2は使わない。

- 決まったコース（四角）の自動走行と、Joypadやキーボードでの手動の操作ができる
- Nav2の例と同じワールド（`tb3_sandbox`、壁で囲まれた柱のある広場）を走り、LiDARの距離をGodotで測る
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

docker compose down                       # 終わったら片付ける
```

Godotの画面では、カメラがロボットを後ろから追う。

自動走行と手動の操作は、箱庭の時刻に同期している。シミュレーションが実時間より遅いときは、全体がゆっくり動くだけで、コースは変わらない。

`check` は、コースを1周して、MuJoCoで計算したロボットの位置と、画面の位置が合っているかなどを判定する。すべて `OK` なら、終了コードは0になる。

- MuJoCoの画面は、表示できない。MuJoCoがGodotの中で動くためである。
- 画面に `Authorization required` などのエラーが出るときは、PC側で `xhost +si:localuser:$USER` を実行する。
- GPUを使っているかは、`docker compose exec dev glxinfo -B` で分かる。`renderer` が `llvmpipe` ならCPUで描画している。
- うまく動かないときは、`hakoniwa_ws/log/` の `conductor`、`godot`、`route`、`drive` の `.out` と `.err` を見る。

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
| LiDARの性能、光線の数、時刻の遅れ | `src/tb3_demo/config/lidar.json`（[doc/07](doc/07_sensors-in-godot.md)） | なし |
| カメラの距離などのGodotの画面 | `src/tb3_demo/godot/` | なし |
| ロボットの部品とセンサーの選択 | `src/tb3_demo/config/burger.json` | なし |
| MuJoCoをGodotに組み込む部分 | `src/tb3_demo/native/`（[doc/08](doc/08_mujoco-in-godot.md)） | `hako-build` |
| 起動するプログラム | `src/tb3_demo/launch/demo.json` | なし |
| シミュレーションの速さ（等倍以下）、プログラムの間で許す時刻の差、制御とGodotの刻み | `src/tb3_demo/config/time.json`（[doc/06](doc/06_time-sync.md)） | なし |
| 手動の速度とボタン | `src/tb3_demo/config/teleop.json` | なし |
| 箱庭の部品 | `hakoniwa_ws/src/` | `hako-build`（変えた部分だけビルドされる） |
| オドメトリの頻度 | `src/tb3_demo/config/odometry.json` | なし |
| IMUの頻度と誤差 | `src/tb3_demo/config/imu.json` | なし |
| 箱庭の部品の版 | `hakoniwa.repos` | 下を参照 |

Godotのエディタも、コンテナの中で使える。

```bash
docker compose exec dev godot --editor --path src/demo/tb3_demo/godot
```

`setup.sh` は、すでにあるリポジトリの版を変えない。サブモジュールは取得せず、`hakoniwa.repos` の部品へのリンクにする（[doc/02](doc/02_environment.md)）。版を変えるときは、`hakoniwa_ws/src/` の該当するフォルダを、自分の変更がないことを確かめてから消し、`setup.sh` と `hako-build` を実行する。

`setup.sh` は、`patches/` にある変更も当てる（`odom` の時刻と、IMUの加速度と誤差の修正と、LiDARとTFを省けるようにする変更。[doc/07](doc/07_sensors-in-godot.md)）。版を変えて当てられなくなったときは、エラーで止まる。

## 設計

- [doc/01_feasibility.md](doc/01_feasibility.md)：実現性の検討
- [doc/02_environment.md](doc/02_environment.md)：Docker環境の設計と、確認した範囲
- [doc/03_manual-operation.md](doc/03_manual-operation.md)：手動操作の構成と、確認した範囲
- [doc/04_appearance.md](doc/04_appearance.md)：障害物とカメラの表示の構成と、確認した範囲
- [doc/05_robot-and-world.md](doc/05_robot-and-world.md)：Nav2側との車体とワールドの違いと、揃えた手順
- [doc/06_time-sync.md](doc/06_time-sync.md)：走行の制御を、箱庭の時刻に同期させる構成と、確認した範囲
- [doc/07_sensors-in-godot.md](doc/07_sensors-in-godot.md)：LiDARをGodotで計測する構成と、ほかのセンサーの方針
- [doc/08_mujoco-in-godot.md](doc/08_mujoco-in-godot.md)：MuJoCoをGodotの中に組み込んだ構成と、確認した範囲

## 公式のOSSへの提案

開発の中で見つけた、公式のリポジトリで直すとよい点をまとめる。まだ、どれも提案していない。`hakoniwa.repos` の版（2027年1月2日の時点で、どちらのリポジトリも最新）で確かめた。`coin_d4_driver` は箱庭の一部ではなく、実機のLiDARのドライバである。

### hakoniwa-mujoco-robots

| | 問題 | 提案 | 今の対処 |
|---|---|---|---|
| 1 | `odom`、`imu`、`joint_states`、`tf` に、箱庭全体の時刻が付く。MuJoCoより進んでいることがあり（このデモの設定では最大20ms）、位置と時刻が合わない（`src/main_for_sample/tb3/main.cpp` の `hako_asset_simulation_time()`） | MuJoCoの時刻を付ける。`mj_step()` のあとに読める位置は刻みの始まりのものなので、`data->time` から1刻み戻す | `patches/` で修正 |
| 2 | `tf` を使わなくても、設定から外すと起動しない。LiDARとIMUも同じ | 設定にないセンサーは、作らずに起動する | LiDARと `tf` は `patches/` で修正 |
| 3 | IMUの加速度に、重力と遠心力が入っていない。車体の座標で見た速度の差だけで計算している（`src/sensors/imu/imu_sensor.cpp`）。測ると、静止中は上下方向が0（正しくは約9.81m/s²）、曲がりながら進む間は左右方向がほぼ0（正しくは平均0.025m/s²）だった | ワールドの座標で見た速度の差から重力を引き、車体の向きに直す | `patches/` で修正 |
| 4 | `laser_scan` に、時刻と座標系の名前が入らない（`include/hakoniwa/pdu/converter/sensor_msgs/laser_scan.hpp`） | ほかのセンサーと同じように、ヘッダーを入れる | LiDARをGodotに移した |
| 5 | LiDARのデータの並びが、メッセージの角度と逆で、左右が反転する（`lds-02.json` の `AscendingOrderOfData: false`） | 逆順のときは、`angle_min` と `angle_increment` も逆にする | 同上 |
| 6 | LiDARの `angle_max` が180度だが、最後の光線は179度で、本数と合わない | `angle_min + (本数 - 1) × angle_increment` にする | 同上 |
| 7 | 何も当たらない方向にも誤差が加わり、7〜8m先に偽の点が出る | 最大距離の値には、誤差を加えない | 同上 |
| 8 | LiDARが、車体が傾いても水平に測る | センサーの向きをそのまま使う | 同上 |
| 9 | 許す時刻の差が、100msに固定されている（`hakoniwa_asset_lifecycle.hpp` の `conductor_cycle_usec`） | 環境変数か設定で変えられるようにする | `conductor.py` を別に起動 |
| 10 | 自動走行（`python/tb3_route_demo.py`）が実際の時間で動き、シミュレーションが遅れるとコースがずれる | 箱庭のアセットにして、シミュレーションの時刻で動かす | `route.py` を作った |
| 11 | 誤差の乱数が、どの軸でも同じになる。軸ごとに乱数を作るが、シードを与えていない（`src/sensors/noise/range_noise.cpp`）。IMUで測ると、加速度の3軸の誤差の相関が1.00だった | 軸ごとに、別のシードを与える | `patches/` で修正 |

### hakoniwa-godot

| | 問題 | 提案 | 今の対処 |
|---|---|---|---|
| 12 | Linuxで、アドオンがリンクエラーになる | CMakeで、静的ライブラリにも `POSITION_INDEPENDENT_CODE` を付ける | `hako-build` で指定 |
| 13 | 一部のメッセージだけをビルドしても、`codec_manifest.json` は全部を並べていて、読み込みに失敗する | ビルドしたものだけを書いたファイルを作る | `config/codec_manifest.json` に差し替え |
| 14 | `message_addon_tool.sh` が、依存するメッセージを含めない。`sensor_msgs` だけを選ぶと `std_msgs` などがなく、`LaserScan.gd` を読み込めない | 依存するものも自動で含める | 型付きの関数を使わず、`send_dict()` と `recv_dict()` を使う |

### coin_d4_driver（実機のLiDAR、LDS-03のROS 2ドライバ）

| | 問題 | 提案 | 今の対処 |
|---|---|---|---|
| 15 | `LaserScan` の `time_increment` の符号が、測った順と合わない。LDS-03は時計回りに測るが、ドライバは順を逆にして反時計回りに並べるので、配列の先頭が最後に測った光線になる。`stamp` も1周の終わりなのに、正の値を入れている（`src/coin_d4_base_handler.cpp` の `parse_lidar_serial_data()`） | `time_increment` を負にする。または、測った順に並べて `angle_increment` を負にし、`stamp` を1周の始まりにする | 実機に合わせ、同じ形で出している（[doc/07](doc/07_sensors-in-godot.md)） |
| 16 | 角度が1本分（約0.9度）小さい。1周の最初の光線（0度）を捨てるのに、次の光線の角度を0度とする。`angle_max` も2πで固定され、本数と合わない（同じ関数） | 捨てずに全部を出すか、`angle_min` を1本分大きくする。`angle_max` は、最後の光線の角度にする | 同上 |

[ROSの定義](https://github.com/ros2/common_interfaces/blob/rolling/sensor_msgs/msg/LaserScan.msg)では、`stamp` は先頭の光線の時刻、`time_increment` は光線の間の時間で、動きながら測った点の位置を補間するのに使う。このため、定義どおりに歪みを直すプログラムに実機のデータを渡すと、動いている間のずれがかえって大きくなる。光線の時刻の誤りは、配列の最後で最大約0.2秒になる。歪みを直さないプログラムには、15は影響しない。以前のLDS-02の[ld08_driver](https://github.com/ROBOTIS-GIT/ld08_driver)にも、15と同じ問題がある。

- 1、2、3、11は、[patches/hakoniwa-mujoco-robots.patch](patches/hakoniwa-mujoco-robots.patch) をそのまま提案の土台にできる（2は、IMUを除く）。ほかは、まだ修正のコードがない。
- 1、3、5、7、10、11、12、14は、動かして確かめた。2、4、6、8、9、13は、ソースを読んで判断したので、提案する前に再現を確かめる。15と16は、ドライバ（`d052e68`、2026年12月18日）の本物のノードに、模擬したLDS-03のパケットを流して確かめた。実機では、まだ確かめていない。その場で旋回させて壁のずれを見ると15を、正面に置いた細い物の角度を見ると16を確かめられる。16は、1周の最初の光線が0度という前提による。
- 既存のプロジェクトに新しい拡張を加えると、`godot --import` が終了時に落ちることがある（4.6.3で4回中3回）。箱庭ではなく、Godot本体かgodot-cppの問題の可能性がある。`hako-build` で避けている。

## ライセンス

[Apache License 2.0](LICENSE)

対象は、このリポジトリのファイルである。他のプロジェクトに由来する部分は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) に示す。取得する箱庭やTurtleBot3のソース、イメージに入るソフトウェアには、それぞれのライセンスが適用される。
