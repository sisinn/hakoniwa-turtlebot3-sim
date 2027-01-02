# 他のプロジェクトに由来する部分

このリポジトリは [Apache License 2.0](LICENSE) で公開する。次のファイルは、他のプロジェクトのファイルを元にしていて、元のライセンスの条件も適用される。

| ファイル | 元のもの | 変更 | ライセンス |
|---|---|---|---|
| `src/tb3_demo/config/lidar.json` | [hakoniwa-mujoco-robots](https://github.com/hakoniwalab/hakoniwa-mujoco-robots) の `config/sensors/lidar/lds-02.json` | 値をLDS-03のものにし、角度の設定を、光線の数と時刻の遅れに替えた | MIT（下の全文） |
| `src/tb3_demo/config/odometry.json` | 同じリポジトリの `config/sensors/odometry/tb3-ground-truth-odom.json` | 頻度を変えた | MIT（下の全文） |
| `src/tb3_demo/config/imu.json` | 同じリポジトリの `config/sensors/imu/tb3-imu.json` | 測る位置を変え、誤差を加えた | MIT（下の全文） |
| `patches/hakoniwa-mujoco-robots.patch` | 同じリポジトリの `src/main_for_sample/tb3/`、`src/robots/tb3/` と、IMUと誤差のソース | `odom` などの時刻と、IMUの加速度と誤差の乱数を直し、LiDARとTFを省けるようにする変更 | MIT（下の全文） |
| `src/tb3_demo/native/simulation.cpp` の、計算の順番と、指令の読み方 | 同じリポジトリの `src/main_for_sample/tb3/main.cpp` と `include/hakoniwa/pdu/adapter/hako_msgs/game_controller_operation.hpp` | Godotの中で動くように書き直した | MIT（下の全文） |
| `src/tb3_demo/config/burger.json` | 同じリポジトリの `config/assets/` にあるTurtleBot3の設定 | このデモに合わせて部品を選び、参照先を変えた | MIT（下の全文） |
| `src/tb3_demo/config/pdu/` | 同じリポジトリの `config/` と、[hakoniwa-godot](https://github.com/hakoniwalab/hakoniwa-godot) の `examples/mujoco/config/` にある通信の定義 | 使わないものを除いた | MIT（下の全文） |
| `src/tb3_demo/config/world.xml`、`doc/05_robot-and-world.md` の付録 | [nav2_minimal_turtlebot_simulation](https://github.com/ros-navigation/nav2_minimal_turtlebot_simulation) の `nav2_minimal_tb3_sim` にある `tb3_sandbox` | 障害物の配置と寸法を、MuJoCoの箱と円柱で表した | [Apache License 2.0](LICENSE) |
| `src/tb3_demo/godot/lidar.gd` の `_send()` の、データの並べ方と値 | [coin_d4_driver](https://github.com/ROBOTIS-GIT/coin_d4_driver) の `src/coin_d4_base_handler.cpp`（Copyright 2025 ROBOTIS CO., LTD.） | GDScriptで書き直した | [Apache License 2.0](LICENSE) |
| `doc/images/` の画像 | [turtlebot3](https://github.com/ROBOTIS-GIT/turtlebot3) の形状データ（Copyright ROBOTIS CO., LTD.） | 画面に表示したものを撮った | [Apache License 2.0](LICENSE) |

`setup.sh` が取得するソースと、イメージに入るソフトウェアは、このリポジトリに含まれない。それぞれのライセンスが適用される。

## hakoniwa-mujoco-robots、hakoniwa-godot

`hakoniwa-godot` の著作権表示は `Copyright (c) 2026 Hakoniwa Lab, LLC` で、ほかの文面は同じである。

```text
MIT License

Copyright (c) 2025 Hakoniwa Lab, LLC

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

```
