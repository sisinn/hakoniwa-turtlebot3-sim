# The Godot addons of the demo: those of hakoniwa-godot, and MuJoCo with the
# TurtleBot3 as one more. Built by hako-build, which passes the folders.
cmake_minimum_required(VERSION 3.20)
project(tb3_godot LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(HAKONIWA_GODOT_DIR "" CACHE PATH "Source of hakoniwa-godot")
set(ROBOTS_DIR "" CACHE PATH "Source of hakoniwa-mujoco-robots")
set(MUJOCO_ROOT /opt/mujoco CACHE PATH "MuJoCo")
set(TB3_ADDON_DIR "" CACHE PATH "Where to put the addon")

# Also brings godot-cpp
add_subdirectory("${HAKONIWA_GODOT_DIR}" hakoniwa-godot)
# Load the installed core, as the Python programs do, not the one in the build folder.
# From install/godot/addons/hakoniwa/bin, where hako-build copies the addon.
set_target_properties(hakoniwa_godot_native PROPERTIES
  BUILD_WITH_INSTALL_RPATH ON
  INSTALL_RPATH "$ORIGIN/../../../../lib"
)

find_library(MUJOCO_LIBRARY mujoco PATHS "${MUJOCO_ROOT}/lib" REQUIRED NO_DEFAULT_PATH)

# The robot and its sensors are the sources of the simulator of Hakoniwa
add_library(tb3_mujoco SHARED
  extension.cpp
  simulation.cpp
  "${ROBOTS_DIR}/src/config/asset_manifest.cpp"
  "${ROBOTS_DIR}/src/robots/tb3/tb3_drive.cpp"
  "${ROBOTS_DIR}/src/robots/tb3/tb3_robot.cpp"
  "${ROBOTS_DIR}/src/robots/tb3/tb3_runtime_config_loader.cpp"
  "${ROBOTS_DIR}/src/sensors/imu/imu_sensor.cpp"
  "${ROBOTS_DIR}/src/sensors/joint_state/joint_state_sensor.cpp"
  "${ROBOTS_DIR}/src/sensors/lidar/lidar_2d_sensor.cpp"
  "${ROBOTS_DIR}/src/sensors/noise/axis_noise.cpp"
  "${ROBOTS_DIR}/src/sensors/noise/range_noise.cpp"
  "${ROBOTS_DIR}/src/sensors/odometry/odometry_sensor.cpp"
  "${ROBOTS_DIR}/src/sensors/tf/tf_publisher.cpp"
)
target_include_directories(tb3_mujoco SYSTEM PRIVATE
  "${ROBOTS_DIR}/include"
  "${ROBOTS_DIR}/src"
  "${ROBOTS_DIR}/thirdparty/nolman/single_include"
  "${HAKONIWA_GODOT_CORE_PRO_DIR}/hakoniwa-pdu-registry/pdu/types"
  "${MUJOCO_ROOT}/include"
)
target_compile_options(tb3_mujoco PRIVATE -Wall)
target_link_libraries(tb3_mujoco PRIVATE godot-cpp "${MUJOCO_LIBRARY}")
set_target_properties(tb3_mujoco PROPERTIES LIBRARY_OUTPUT_DIRECTORY "${TB3_ADDON_DIR}")
configure_file(tb3_mujoco.gdextension "${TB3_ADDON_DIR}/tb3_mujoco.gdextension" COPYONLY)
