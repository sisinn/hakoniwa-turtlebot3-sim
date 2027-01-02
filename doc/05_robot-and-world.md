# 05. Nav2側との車体とワールドの違いと、揃える手順

段階4でROS 2とつなぐ前に、`ros2-devenv-turtlebot3-nav2`（以下、Nav2側）とこのリポジトリ（以下、箱庭側）の車体とワールドの違いを調べ、揃える手順をまとめる。

- 時期：2027年1月
- 状態：3章の手順を、このリポジトリに適用した。本文の「箱庭側」のワールドは、適用する前のものである
- 調べた版：Nav2側は `54fa582`、その定義を置く [model-definition-turtlebot3-nav2](https://github.com/sisinn/model-definition-turtlebot3-nav2)（以下、定義リポジトリ）は `0.0.4`

---

## 1. 結論

**車体はBurgerのまま変えない。箱庭側のワールドだけを `tb3_sandbox`（壁で囲まれた、柱9本の広場）に替え、Nav2側はBurgerを指定して起動する。**

```bash
# Nav2側。ワールドは、標準の tb3_sandbox のまま
ros2 launch tb3_operation nav2_launch.py body_model:=tb3_burger sensor_model:=tb3_burger_kit
```

はじめは、箱庭側をWaffleに替える結論だった。Nav2側にBurgerがなかったためである。その後、Nav2側が次のように変わり、理由がなくなった。

| Nav2側で変わったこと | 影響 |
|---|---|
| ワールド、車体、センサーを、起動の引数で選べる | Nav2側は、引数だけで箱庭側に合わせられる |
| Burgerが加わり、`tb3_sandbox` を地図ありとSLAMで1回ずつ完走している（Nav2側の記録） | Burger用のNav2の設定を作らなくてよい |
| 車体とセンサーを、TurtleBot3の公式のURDFの値に揃えた | 箱庭のモデルと、寸法も質量も同じになった（2章） |

**比べた案**

| 案 | 箱庭側の作業 | Nav2側の作業 | 判断 |
|---|---|---|---|
| **Burger、`tb3_sandbox`** | ワールド、コース、カメラの設定 | なし | **採用** |
| Waffle、`tb3_sandbox` | 上に加えて、シミュレータの入れ替えと、Godot用の車体の作成 | なし | カメラを使うときに考える（5章） |
| Burger、今の箱庭のワールド | なし | ワールドと地図を作る | 壁がなく、柱もまばらなので、位置の推定に向かない |
| `depot`（倉庫） | 建物の形を取り込む。`world.gd` は、箱と円柱しか描けない | なし | 手間が大きい |

---

## 2. 違い

### 車体：同じ

Nav2側の起動ファイルが作るURDFと、箱庭のMuJoCoのモデルを、部品ごとに比べた。**BurgerもWaffleも、部品の位置と向き、質量、衝突判定の形がすべて一致した**（位置の差は0.001mm未満）。Waffleのカメラの内側の座標系だけは、向きが違う。

| 項目 | Burger（両方とも） | Waffle（両方とも） |
|---|---|---|
| 左右の車輪の間隔 | 0.160m | 0.288m |
| 車輪の半径 | 0.033m | 0.033m |
| 本体の箱（長さ×幅×高さ） | 0.140×0.140×0.143m | 0.266×0.266×0.094m |
| LiDARの位置（車軸の中心から、床からの高さ） | 後ろ0.032m、0.182m | 後ろ0.064m、0.132m |
| 本体の質量 | 0.83kg | 1.37kg |
| カメラ | なし | Nav2側は映像と点群が出る。箱庭側は形だけ |

### 動きとセンサー（Burger）

| 項目 | Nav2側 | 箱庭側 |
|---|---|---|
| 最大の速度 | 0.22m/s | 0.22m/s |
| 最大の旋回 | 2.84rad/s（Nav2の指令は、2.0rad/sまで） | 標準は1.2rad/s |
| 最大の加速度、旋回の加速度 | 1.0m/s²、2.0rad/s² | 標準は0.1m/s²、0.5rad/s² |
| LiDARの範囲 | 0.12〜20m | 0.16〜8m。その後、0.05〜12mにした（[07](07_sensors-in-godot.md)） |
| LiDARの誤差（標準偏差） | 1cm | 0.3m未満は1cm、6mまでは距離の3%、その先は5%。その後、1m未満は1cm、その先は2cmにした |
| LiDARの本数、回数 | 360本、毎秒5回 | 同じ。その後、今の実機（LDS-03）と同じ400本、毎秒10回にした |
| オドメトリの回数 | 毎秒30回 | 毎秒50回。その後、250回にした（[07](07_sensors-in-godot.md)） |
| IMUの回数、誤差 | 毎秒200回、あり | 毎秒100回、なし。その後、どちらもNav2側に合わせた（[07](07_sensors-in-godot.md)） |

箱庭側の速度と加速度の上限は、環境変数で変えられる（5章）。

### ワールド

| 項目 | Nav2側：`tb3_sandbox` | 箱庭側：`config/world.xml` |
|---|---|---|
| 広さ | 六角形の壁の中。向かい合う壁の間は約5.1m | 壁なし。半径5mの輪の上に、円柱が12本 |
| 中の障害物 | 円柱9本（半径0.15m、1.1m間隔）、六角柱5個 | 箱2個、円柱1本 |
| ロボットの開始位置 | (-2.0, -0.5) | (0, 0) |
| 座標の原点 | 中央の円柱の中心。地図の原点も同じ | ロボットの開始位置 |

Nav2側の壁と六角柱はメッシュだが、正六角形なので、箱を組み合わせて同じ形にできる。付録の形をNav2の地図と比べると、地図で障害物になっている870マス（1マス5cm）のすべてが、形から10cm以内にあった。

---

## 3. 揃える手順

変えるのは、`src/tb3_demo/` の3つのファイルだけである。イメージの作り直しも、`hako-build` も要らない。

| ファイル | 変えること | 理由 |
|---|---|---|
| `config/world.xml` | 障害物の `<geom>` を、付録のものにすべて置き換える。`ground` は残す | Nav2側と同じワールドにする。Godotも、同じファイルを読む |
| `config/world.xml` | ロボットの開始位置を、`<body name="robot" pos="-2 -0.5 0.02">` にする | Nav2側の `world.yaml` の `start` に合わせる |
| `launch/demo.json` の `route` | `--pattern` を `square`、`--forward-sec` を `3` にし、`--turn-sec` `1.8` を加える | 今の8の字は、走るたびに位置がずれ、3周すると壁に当たる |
| `godot/main.tscn` の `Camera3D` | `distance = 0.8`、`height = 1.2`、`ahead = 0.3` を加える | 壁の高さは0.97mで、今のカメラ（ロボットの上0.75m）の視界を塞ぐ |

次のコマンドで確かめる。

```bash
docker compose exec dev hako-env demo.py check --headless
docker compose exec dev hako-env demo.py check --manual --headless
```

元に戻すときは、3つのファイルをGitで戻す。

---

## 4. 試した結果

![左がMuJoCo、右がGodot。Burgerとtb3_sandbox](images/05_burger-sandbox.png)

| 項目 | 結果 |
|---|---|
| `check`（3章の変更をすべて入れた状態） | 合格。位置のずれは0.1mm以下。LiDARの点は、すべて障害物の表面に載った |
| `check --manual` | 合格 |
| 四角のコースを3周 | 壁や柱に当たらなかった。最も近い柱まで、ロボットの中心から0.35m（角からは約0.2m） |
| 8の字のコースを3周 | **壁に当たった** |
| 旋回の上限を1.9rad/s、2.0rad/s²に上げて、その場で旋回 | 車輪の速さから求めた旋回は1.89rad/sで、指令どおりだった。位置のずれは約5mm |
| MuJoCoとGodotの画面を、両方GPUで表示する | 上の画像のとおり、ロボットが壁に隠れずに見えた。MuJoCoの視点は、マウスでロボットに寄せた |
| 同じことを、CPUの描画で行う | シミュレーションが遅れ、四角に走らずに柱に当たった。その後、コースを箱庭の時刻に同期させて直した（[06](06_time-sync.md)） |

箱庭側とNav2をつないだ走行は、試していない。

---

## 5. 段階4で扱うこと

| 項目 | 内容 |
|---|---|
| Gazeboなしの起動 | `nav2_launch.py` は、必ずGazeboを起動する。Nav2側に、Gazeboを起動しない引数か、別の起動ファイルが要る。Gazeboが出していた `/clock` も、箱庭から出す |
| TFの重なり | Nav2側の `robot_state_publisher` は、`base_scan` を `sensor_kit_base_link` の下に置く。箱庭の `tf` は、`base_link` の下に置くので、両方を流すと、親が2つになる。箱庭の `tf` は、その後なくした（[07](07_sensors-in-godot.md)）。中継で、`odom` から `odom` → `base_footprint` だけを作って流す。位置は同じなので、残りはNav2側のものをそのまま使える |
| 速度と加速度の上限 | `HAKO_TB3_MAX_YAW_RATE=2.84`、`HAKO_TB3_MAX_LINEAR_ACCELERATION=1.0`、`HAKO_TB3_MAX_YAW_ACCELERATION=2.0` にすると、Gazeboと同じになる（2.84rad/sでの旋回は、試していない） |
| 小さい指令 | 箱庭は標準で、上限の10%未満の指令を0にする。`HAKO_TB3_COMMAND_DEADZONE=0` にする |
| 指令の形 | Nav2は速度（`TwistStamped`）を送り、箱庭はJoypadの倒し具合を受け取る。中継で、速度を上限で割る |
| LiDARのデータ | 時刻と `base_scan` が入るようになった（[07](07_sensors-in-godot.md)）。中継で直す必要はない |
| オドメトリの原点 | Gazeboは開始位置が原点になる。箱庭はワールドの座標をそのまま出すので、(-2.0, -0.5) から始まる。SLAMの地図の原点が変わり、`navigate.py --slam` の目的地とずれる可能性がある |
| `navigate.py` の位置の確認 | Gazeboのコマンド（`gz model`）で実際の位置を調べている。箱庭から取る方法に変える |
| LiDARの誤差 | 箱庭の方が大きい（その後、小さくした）。位置の推定に影響するかは、走らせて確かめる |

**定義リポジトリを、箱庭側から直接読み込むことは、今はしない。** 中身はGazebo用で、`tb3_sandbox` の形もそこにはなく、`nav2_minimal_tb3_sim` を参照している。車体の値はすでに一致していて、写すのは開始位置だけである。ワールドを増やすときに、箱庭用の `world.xml` も定義リポジトリに置くかを考える。

**Waffleに替えるのは、カメラの映像や点群をNav2で使うときである。** 箱庭側でカメラの映像を出す作業も要る。車体を替える手順は、この文書の前の版（`git show 5336706:doc/05_robot-and-world.md` の3.2と3.3）にある。

---

## 付録：`tb3_sandbox` の障害物

`config/world.xml` の `<worldbody>` に入れる。六角柱は3つの箱、壁は6つの箱でできている。

```xml
<geom name="one_one" type="cylinder" pos="-1.1 -1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="one_two" type="cylinder" pos="-1.1 0 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="one_three" type="cylinder" pos="-1.1 1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="two_one" type="cylinder" pos="0 -1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="two_two" type="cylinder" pos="0 0 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="two_three" type="cylinder" pos="0 1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="three_one" type="cylinder" pos="1.1 -1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="three_two" type="cylinder" pos="1.1 0 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="three_three" type="cylinder" pos="1.1 1.1 0.25" size="0.15 0.25" rgba="0.7 0.7 0.7 1"/>
<geom name="head_1" type="box" pos="3.5 0 0.516" size="1.016 0.5866 1.016" euler="0 0 0.5236" rgba="0.2 0.5 0.3 1"/>
<geom name="head_2" type="box" pos="3.5 0 0.516" size="1.016 0.5866 1.016" euler="0 0 1.5708" rgba="0.2 0.5 0.3 1"/>
<geom name="head_3" type="box" pos="3.5 0 0.516" size="1.016 0.5866 1.016" euler="0 0 2.618" rgba="0.2 0.5 0.3 1"/>
<geom name="left_hand_1" type="box" pos="1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 0.5236" rgba="0.2 0.5 0.3 1"/>
<geom name="left_hand_2" type="box" pos="1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 1.5708" rgba="0.2 0.5 0.3 1"/>
<geom name="left_hand_3" type="box" pos="1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 2.618" rgba="0.2 0.5 0.3 1"/>
<geom name="right_hand_1" type="box" pos="1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 0.5236" rgba="0.2 0.5 0.3 1"/>
<geom name="right_hand_2" type="box" pos="1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 1.5708" rgba="0.2 0.5 0.3 1"/>
<geom name="right_hand_3" type="box" pos="1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 2.618" rgba="0.2 0.5 0.3 1"/>
<geom name="left_foot_1" type="box" pos="-1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 0.5236" rgba="0.2 0.5 0.3 1"/>
<geom name="left_foot_2" type="box" pos="-1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 1.5708" rgba="0.2 0.5 0.3 1"/>
<geom name="left_foot_3" type="box" pos="-1.8 2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 2.618" rgba="0.2 0.5 0.3 1"/>
<geom name="right_foot_1" type="box" pos="-1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 0.5236" rgba="0.2 0.5 0.3 1"/>
<geom name="right_foot_2" type="box" pos="-1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 1.5708" rgba="0.2 0.5 0.3 1"/>
<geom name="right_foot_3" type="box" pos="-1.8 -2.7 0.6985" size="0.6985 0.4033 0.6985" euler="0 0 2.618" rgba="0.2 0.5 0.3 1"/>
<geom name="wall_1" type="box" pos="2.3372 1.3494 0.335" size="0.1587 1.6498 0.635" euler="0 0 0.5236" rgba="0.55 0.55 0.6 1"/>
<geom name="wall_2" type="box" pos="0 2.6988 0.335" size="0.1587 1.6498 0.635" euler="0 0 1.5708" rgba="0.55 0.55 0.6 1"/>
<geom name="wall_3" type="box" pos="-2.3372 1.3494 0.335" size="0.1587 1.6498 0.635" euler="0 0 2.618" rgba="0.55 0.55 0.6 1"/>
<geom name="wall_4" type="box" pos="-2.3372 -1.3494 0.335" size="0.1587 1.6498 0.635" euler="0 0 0.5236" rgba="0.55 0.55 0.6 1"/>
<geom name="wall_5" type="box" pos="0 -2.6988 0.335" size="0.1587 1.6498 0.635" euler="0 0 1.5708" rgba="0.55 0.55 0.6 1"/>
<geom name="wall_6" type="box" pos="2.3372 -1.3494 0.335" size="0.1587 1.6498 0.635" euler="0 0 2.618" rgba="0.55 0.55 0.6 1"/>
```
