// The TurtleBot3 in MuJoCo, without anything of Godot. It uses the robot and the
// sensors of hakoniwa-mujoco-robots, in the order of its
// src/main_for_sample/tb3/main.cpp. Time and communication are up to the caller.
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <vector>

namespace tb3 {

struct Pose {
  std::array<double, 3> position;
  std::array<double, 9> rotation;  // Row by row
};

class Simulation {
 public:
  // Throws std::exception if the robot cannot be made from the manifest
  explicit Simulation(const std::string& manifest);
  ~Simulation();

  // The newest hako_msgs/GameControllerOperation, as bytes. It holds until the next.
  void command(const char* pdu, std::size_t size);

  // Makes one step of MuJoCo. time() and pose() then are those of the start of
  // the step, because that is what mj_step() leaves. Between steps, they agree.
  void step();
  std::int64_t time() const;      // ns
  std::int64_t timestep() const;  // ns
  Pose pose(const std::string& body) const;
  const std::string& odometry_body() const;

  // The names of all messages that take_messages() can have
  std::vector<std::string> pdu_names() const;

  // The newest message of each sensor since the last call: PDU name and bytes.
  std::map<std::string, std::vector<char>> take_messages();

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

}  // namespace tb3
