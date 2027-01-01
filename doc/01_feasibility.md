# 01. 実現性の検討

箱庭で、MuJoCoとGodotを使ってTurtleBot3を動かすデモを、Docker（Ubuntu 26.04）上に作れるかを検討した。

- 時期：2027年1月
- 状態：使い捨てのコンテナで、自動走行のデモが動くところまで確認した。その後、6章の段階1（[02](02_environment.md)）、段階2（[03](03_manual-operation.md)）、段階3（[04](04_appearance.md)）を作った

---

## 1. 結論

**作れる。** 箱庭の公式の部品だけで、Ubuntu 26.04のコンテナでTurtleBot3が走り、MuJoCoとGodotの両方に表示された。

ただし、公式の手順のままでは動かない。公式のデモはmacOSで確認されたもので、Linuxでは3か所の対処が要る（3章）。
また、公式のGodotの画面は最小限で、障害物もLiDARも表示されない。デモとして見せるには、画面を自分たちで作る必要がある（5章）。

![左がMuJoCo、右がGodot](images/01_trial.png)

---

## 2. 構成

```mermaid
flowchart LR
    input["操作<br/>Joypad / キーボード / 自動走行<br/>（Python）"]
    mujoco["MuJoCo<br/>物理計算、LiDAR、IMU<br/>（C++）"]
    godot["Godot<br/>3D表示"]
    subgraph shm["箱庭（共有メモリ）：データの受け渡しと、時刻の同期"]
        cmd["hako_cmd_game"]
        state["base_link_pos<br/>joint_states"]
        scan["laser_scan"]
    end
    input --> cmd --> mujoco
    mujoco --> state --> godot
    mujoco --> scan -.->|"公式の画面では未使用"| godot
```

動きを計算するのはMuJoCoだけで、Godotは結果を表示する。ROS 2は使わない。

| 部品（リポジトリ） | 役割 |
|---|---|
| `hakoniwa-core-pro` | 共有メモリと時刻の同期 |
| `hakoniwa-pdu-endpoint`、`hakoniwa-pdu-python` | データの送受信。起動ツール（Launcher）も含む |
| `hakoniwa-mujoco-robots` | TurtleBot3のシミュレータ |
| `hakoniwa-godot` | Godotを箱庭につなぐアドオン |
| `hakoniwa-mbody-registry` | TurtleBot3のモデル（MuJoCo用とGodot用） |
| `hakoniwa-business-pack` | 上の部品をまとめてビルドするツールと、デモの手順（Recipe） |

`hakoniwa-getting-started` は2026年6月から更新がなく、手順はWindows向けである。
`hakoniwa-business-pack` のRecipe `mujoco-turtlebot3-godot` が同じ内容の新しい版なので、こちらを土台にする。

---

## 3. 試した結果

`ubuntu:26.04` のコンテナで、上のRecipeを実行した。Python 3.14、GCC 15.2、CMake 4.2、Godot 4.6.3、MuJoCo 4.2.0を使った。

| 確認したこと | 結果 |
|---|---|
| 共通部品（core-pro、pdu-python、pdu-endpoint）のビルド | 成功 |
| TurtleBot3のシミュレータのビルド | 成功 |
| Godotのアドオンのビルド | そのままでは失敗。下の対処1で成功 |
| MuJoCo、Godot、自動走行をまとめて起動し、終了する | そのままでは失敗。下の対処2で成功 |
| MuJoCoとGodotの位置が一致する | 一致した（停止位置の水平座標で比較） |

### 必要だった対処

| | 問題 | 対処 |
|---|---|---|
| 1 | Godotのアドオンが、Linuxではリンクエラーになる | CMakeに `-DCMAKE_POSITION_INDEPENDENT_CODE=ON` を付ける |
| 2 | ロボットの形状データ（STL）がリポジトリに入っておらず、MuJoCoが起動しない | `hakoniwa-mbody-registry` の `tools/fetch.py` で取得する |
| 3 | Recipeの `doctor` はmacOSの確認項目が固定で書かれ、Linuxでは必ず失敗する（コードを読んで判断） | 使わず、確認は自分たちで用意する |

### 速度

シミュレーションの時刻が、実際の時間の何倍で進むかを測った（各18秒、1回ずつ）。1.0なら実時間どおりである。

| 描画 | MuJoCoの画面 | Godotの画面 | 速度 |
|---|---|---|---|
| CPU | なし | なし | 0.96 |
| CPU | **あり** | なし | **0.42** |
| CPU | なし | あり | 1.01 |
| GPU（AMD Radeon 890M） | なし | あり | 1.01 |
| GPU（AMD Radeon 890M） | あり | あり | 1.01 |

CPUで描画すると、MuJoCoの画面がシミュレーションを遅らせる。**GPUがない環境では、MuJoCoの画面を出さない設定にする。** Godotの画面は、CPUでも遅れない。

---

## 4. Docker環境の方針

[02_environment.md](02_environment.md) に移した。

### 今回動いた組み合わせ

| リポジトリ | コミット |
|---|---|
| `hakoniwa-business-pack` | `71f4116def42e7607e4c0c4c77086b57aa81d356` |
| `hakoniwa-core-pro` | `ae511704f558699a454bb8cf3e31ec9265391779` |
| `hakoniwa-pdu-endpoint` | `ae07b0a19a49743c30a902cbbdb0fb30f4763c8c` |
| `hakoniwa-pdu-python` | `d248c82ed6c274bd1b422d2ec3674ef90407f50c` |
| `hakoniwa-mujoco-robots` | `609185a6355a4ffae5482de0cbda042d23a4605c` |
| `hakoniwa-mbody-registry` | `d7be09ea452be956f8590f442ca882a11b6f3826` |
| `hakoniwa-godot` | `f62b8a7455663f03db9f475c5498486cbc094992` |

形状データは `ROBOTIS-GIT/turtlebot3` の `humble` ブランチ（`68c10923b42b144d13abaeab4090ad7590cdcf9c`）から取得した。公式のツールはブランチ名で取得するため、これもコミットを固定する。

---

## 5. 足りないもの

| 項目 | 公式の状態 | 案 |
|---|---|---|
| 走る場所 | Recipeの床には、障害物が1つだけある。Godotには表示されない | 障害物が15個ある `turtlebot3_burger_world.xml` の配置を使い、Godotにも同じものを置く |
| Godotのカメラ | 遠くに固定され、ロボットが小さい | ロボットを追うカメラにする |
| LiDARの表示 | Godotにはない。別のPythonの画面はある | `laser_scan` を読んで、Godotに点で表示する |
| 操作 | Joypadと自動走行だけ | キーボードを加える。送るデータはJoypadと同じ形式にする |

---

## 6. 進め方（案）

| 段階 | 作るもの | 完了の条件 |
|---|---|---|
| 1. 環境（完了） | Dockerfile、Compose、起動と確認のスクリプト | 何もない状態からビルドし、自動走行がGodotに表示される。画面なしでも成否を判定できる |
| 2. 操作（完了） | キーボードとJoypad | 手で走らせられる。手を離すと止まる |
| 3. 見た目（完了） | 障害物、追うカメラ、LiDARの表示 | MuJoCoとGodotで、障害物とロボットの位置が合う |
| 4. ROS 2との接続（後回し） | `ros2-devenv`、`ros2-devenv-turtlebot3-nav2` の上に重ねる手順と、`hakoniwa-pdu-ros` による中継 | ROS 2から走らせ、LiDARをRVizで見られる |

---

## 7. 注意点と、確認していないこと

- 画面は、Sway（画面なしのモード）とXvfbで確認した。普通のデスクトップでは確認していない。
- 確認したのはBurgerだけで、WaffleとWaffle Piは動かしていない。
- ROS 2との接続は、資料を読んだだけである。
- 箱庭の各リポジトリはMITライセンス、ロボットの形状データはApache 2.0である（後者は `hakoniwa-business-pack` の記載による）。

---

## 8. 参考にしたリポジトリ

| リポジトリ | 内容 |
|---|---|
| [hakoniwa-getting-started](https://github.com/hakoniwalab/hakoniwa-getting-started) | 箱庭の入門の手順。更新が止まっていて、Linuxの手順が足りない |
| [hakoniwa-business-pack](https://github.com/hakoniwalab/hakoniwa-business-pack) | 箱庭について、生成AIが読み込む情報をまとめたもの |
| [ros2-devenv](https://github.com/sisinn/ros2-devenv) | ROS 2のDocker環境の例 |
| [ros2-devenv-turtlebot3-nav2](https://github.com/sisinn/ros2-devenv-turtlebot3-nav2) | 上の環境に、TurtleBot3とNav2を重ねた例 |
