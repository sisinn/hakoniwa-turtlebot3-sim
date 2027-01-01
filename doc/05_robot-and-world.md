# 05. Nav2側との車体とワールドの違いと、入れ替えの手順

段階4でROS 2とつなぐ前に、`ros2-devenv-turtlebot3-nav2`（以下、Nav2側）とこのリポジトリ（以下、箱庭側）の車体とワールドの違いを調べ、揃える手順をまとめる。

- 時期：2027年1月
- 状態：3章の手順は、このリポジトリと `hakoniwa_ws` の写しで最後まで試した。**このリポジトリにはまだ適用していない**

---

## 1. 結論

**箱庭側を、Nav2側に合わせる。** 車体をBurgerからWaffleに、ワールドを `tb3_sandbox`（壁で囲まれた、柱9本の広場）に替える。

| | 箱庭側をNav2側に合わせる | Nav2側を箱庭側に合わせる |
|---|---|---|
| 車体 | 箱庭に、Waffle用のシミュレータとモデルがある | 使っているパッケージ（`nav2_minimal_tb3_sim`）に、Burgerがない。モデル、起動ファイル、Nav2の設定を作る |
| ワールド | 箱と円柱だけで、同じ形を作れる | Gazebo用のワールドを作る |
| 地図 | Nav2の地図をそのまま使える | 作り直す |
| `navigate.py` の目的地 | そのまま使える | 決め直す |

---

## 2. 違い

### 車体

| 項目 | Nav2側：Waffle | 箱庭側：Burger | 入れ替え後：箱庭のWaffle |
|---|---|---|---|
| 左右の車輪の間隔 | 0.287m | 0.160m | 0.288m |
| 車輪の半径 | 0.033m | 0.033m | 0.033m |
| 本体の箱（長さ×幅×高さ） | 0.265×0.265×0.089m | 0.140×0.140×0.143m | 0.266×0.266×0.094m |
| LiDARの位置（車軸の中心から、床からの高さ） | 後ろ0.064m、0.15m | 後ろ0.032m、0.182m | 後ろ0.064m、0.132m |
| 後ろのキャスター | 2個（球） | 1個（箱） | 2個（箱） |
| カメラ | あり | なし | 形だけ |
| 本体の質量 | 1.0kg | 0.83kg | 1.37kg |

- Nav2側の値は、Gazeboが読む `gz_waffle.sdf.xacro` のものである。座標変換に使う `turtlebot3_waffle.urdf` では、LiDARの高さが0.132mで、箱庭のWaffleと同じになる。
- Nav2の設定にある機体の半径（0.22m）は、Waffleの大きさに合っている。Burgerには大きすぎる。

### 動きとセンサー

| 項目 | Nav2側 | 箱庭側 |
|---|---|---|
| 最大の速度、旋回 | 0.46m/s、1.9rad/s（Nav2の指令は、0.5m/sまで） | 標準は0.22m/s、1.2rad/s。環境変数で変えられる |
| 最大の加速度、旋回の加速度 | 1.0m/s²、2.0rad/s² | 標準は0.1m/s²、0.5rad/s² |
| LiDARの範囲 | 20mまで | 0.16〜8m |
| LiDARの誤差（標準偏差） | 1cm | 0.3m未満は1cm、6mまでは距離の3% |
| LiDARの本数、回数 | 360本、毎秒5回 | 同じ |

Burgerのシミュレータも、Waffleのシミュレータも、速度と加速度の標準の値は同じである。

### ワールド

| 項目 | Nav2側：`tb3_sandbox` | 箱庭側：`config/world.xml` |
|---|---|---|
| 広さ | 六角形の壁の中。向かい合う壁の間は約5.1m | 壁なし。半径5mの輪の上に、円柱が12本 |
| 中の障害物 | 円柱9本（半径0.15m、1.1m間隔）、六角柱5個 | 箱2個、円柱1本 |
| ロボットの開始位置 | (-2.0, -0.5) | (0, 0) |
| 座標の原点 | 中央の円柱の中心。地図の原点も同じ | ロボットの開始位置 |

Nav2側の壁と六角柱はメッシュだが、正六角形なので、箱を組み合わせて同じ形にできる。付録の形をNav2の地図と比べると、地図で障害物になっている870マス（1マス5cm）のすべてが、形から10cm以内にあった。

---

## 3. 入れ替えの手順

ファイルの場所は、`src/tb3_demo/` から書く。公式の部品は `hakoniwa_ws/src/` にある。

### 3.1 ワールド

`config/world.xml` を変える。Godotも同じファイルを読むので、ほかに直すところはない。

1. 障害物の `<geom>` を、付録のものにすべて置き換える。`ground` は残す。
2. ロボットの開始位置を、`<body name="robot" pos="-2 -0.5 0.02">` にする。

### 3.2 車体（MuJoCo）

| ファイル | 変えること |
|---|---|
| `hako-build`（`build_sim`） | `tb3_sim_burger` を `tb3_sim_waffle` に、`turtlebot3_burger` を `turtlebot3_waffle` に変える（全部） |
| `config/world.xml` | `<model>` の `file` にある `turtlebot3_burger`（2か所）を `turtlebot3_waffle` に変える。`name` と、`<attach>` の `model` も合わせる |
| `config/burger.json` | `waffle.json` に名前を変え、`name` と `description` を直す |
| `launch/demo.json` | `command` を `tb3_sim_waffle` に、`burger.json` を `waffle.json` に変える |
| `config/teleop.json` | `linear` の0.22（2か所）を、Waffleの上限の0.26に変える |

**シミュレータも必ず `tb3_sim_waffle` に替える。** 車輪の間隔が、プログラムに入っているためである。`tb3_sim_burger` のまま動かしても、`check` は全項目が合格になるが、旋回は指令の約56%の速さになる。

### 3.3 車体（Godot）

`hakoniwa-mbody-registry` にあるWaffleの表示用の部品は、衝突判定用の箱と円柱だけである。そのまま使うと、ロボットが箱に見える。本体だけは、`waffle_base.stl` から作る。

**1. 本体の部品を作る。** PCで、次を `make_body.py` に保存して実行する。作った `base_link.glb` は約6MBになる。

```python
import sys
import trimesh

source, output = sys.argv[1:]
mesh = trimesh.load(source)
mesh.merge_vertices()
mesh.apply_scale(0.001)
mesh.apply_translation((-0.064, 0, 0))  # As in turtlebot3_waffle.urdf
mesh.visual = trimesh.visual.TextureVisuals(
    material=trimesh.visual.material.PBRMaterial(
        baseColorFactor=[64, 64, 64, 255], roughnessFactor=0.8, metallicFactor=0.0))
scene = trimesh.Scene(base_frame='world')
scene.graph.update(frame_from='world', frame_to='base_link')
# The scene of step 2 looks for this name
scene.add_geometry(mesh, node_name='base_link_visual_0', geom_name='base_link_visual_0',
                   parent_node_name='base_link')
scene.export(output)
```

```bash
uv run --no-project --with trimesh --with numpy --with scipy python make_body.py \
  ../hakoniwa_ws/src/turtlebot3/turtlebot3_description/meshes/bases/waffle_base.stl base_link.glb
```

**2. 場面を作る。** `bodies/turtlebot3_waffle/config/viewer.recipe.yaml` を別の場所に写し、`mjcf` を絶対パスに変え、`fixed_bodies` に次の3つを加える。元のままだと、カメラとキャスターが車体の中心に置かれる。

```yaml
  - caster_back_right_link
  - caster_back_left_link
  - camera_link
```

次を実行する。`<registry>` は `hakoniwa-mbody-registry` の場所である。

```bash
uv run --no-project --with pyyaml python <registry>/tools/hako_viewer_model_gen.py recipe.yaml -o model.json
uv run --no-project --with pyyaml python <registry>/tools/hako_godot_scene_gen.py model.json -o waffle.tscn \
  --scene-config <registry>/bodies/turtlebot3_waffle/config/godot_scene.yaml
```

**3. 置き換える。**

- `waffle.tscn` を `godot/` に置き、`godot/main.tscn` の `res://assets/TurtleBot3.generated.tscn` を `res://waffle.tscn` に変える。
- `hako-build`（`build_godot`）で、部品を `install/godot/assets/parts/` に次の順で写すようにする。`TurtleBot3.generated.tscn` は写さない。
  1. `bodies/turtlebot3_waffle/generated/parts/` の全部
  2. `bodies/turtlebot3/generated/parts/` の `wheel_left_link.glb`、`wheel_right_link.glb`、`base_scan.glb`（車輪とLiDARは、Burgerと同じ形である）
  3. 手順1の `base_link.glb`。リポジトリに置き、そこから写す

車輪の動きの設定（`robot_sync.profile.json`）は、BurgerとWaffleで同じなので、変えない。

### 3.4 コースとカメラ

| ファイル | 変えること | 理由 |
|---|---|---|
| `launch/demo.json` の `route` | `--pattern` を `square`、`--forward-sec` を `3` にし、`--turn-sec` `1.8` を加える | 今の8の字は、走るたびに位置がずれ、3周すると壁に当たる |
| `godot/main.tscn` の `Camera3D` | `distance = 0.8`、`height = 1.2`、`ahead = 0.3` を加える | 壁（高さ0.97m）が、カメラの視界を塞ぐ |

### 3.5 反映と確認

`hako-build` はイメージに入っているので、イメージから作り直す。

```bash
docker compose build && docker compose up -d
docker compose exec dev hako-build
docker compose exec dev hako-env demo.py check --headless
docker compose exec dev hako-env demo.py check --manual --headless
```

元に戻すときは、変更したファイルをGitで戻し、同じコマンドを実行する。

---

## 4. 試した結果

![左がMuJoCo、右がGodot。Waffleとtb3_sandbox](images/05_waffle-sandbox.png)

| 項目 | 結果 |
|---|---|
| `check` | 合格。位置のずれは1mm未満。LiDARの点は、すべて障害物の表面に載った |
| `check --manual` | 合格。最大の速度は0.26m/sになった |
| 四角のコースを3周 | 壁や柱に当たらなかった。LiDARが測った最短の距離は0.30m |
| 8の字のコースを3周 | 壁に当たる位置まで進んだ |

3.5のうち、イメージの作り直しは試していない。変えた `hako-build` をコンテナに渡して実行した。本体などの部品は、手で写した。

---

## 5. 段階4に残る違い

車体とワールドを揃えても、次の違いは残る。段階4で扱う。

| 違い | 影響 |
|---|---|
| 速度と加速度の上限 | Nav2は、箱庭の標準の上限より速い指令を出す。環境変数（`HAKO_TB3_MAX_*`）で、Gazebo側の値に合わせる必要がある |
| LiDARのデータに、時刻と座標系の名前が入っていない | 中継で、時刻と `base_scan` を入れる必要がある |
| オドメトリの原点 | Gazeboは開始位置が原点になる。箱庭はワールドの座標をそのまま出すので、開始位置は (-2.0, -0.5) になる。SLAMの地図の原点が変わり、`navigate.py --slam` の目的地とずれる可能性がある |
| `navigate.py` の位置の確認 | Gazeboのコマンド（`gz model`）で実際の位置を調べている。箱庭から取る方法に変える必要がある |
| LiDARの誤差 | 箱庭の方が大きい。位置の推定に影響するかは、走らせて確かめる |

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
