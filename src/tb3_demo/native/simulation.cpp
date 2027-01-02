#include "simulation.hpp"

#include <algorithm>
#include <cmath>
#include <iostream>
#include <optional>
#include <stdexcept>

#include <mujoco/mujoco.h>

#include "config/asset_manifest.hpp"
#include "physics/physics_impl.hpp"
#include "robots/tb3/tb3_robot.hpp"
#include "robots/tb3/tb3_runtime_config_loader.hpp"

#include "geometry_msgs/pdu_cpptype_conv_Twist.hpp"
#include "hako_msgs/pdu_cpptype_conv_GameControllerOperation.hpp"
#include "nav_msgs/pdu_cpptype_conv_Odometry.hpp"
#include "sensor_msgs/pdu_cpptype_conv_Imu.hpp"
// As in the joint_state.hpp adapter of hakoniwa-mujoco-robots: the generated file
// calls these two by another name than the one they have
#define hako_convert_pdu2cpp_array_string_varray hako_convert_pdu2ros_array_string_varray
#define hako_convert_cpp2pdu_array_string_varray hako_convert_ros2pdu_array_string_varray
#include "sensor_msgs/pdu_cpptype_conv_JointState.hpp"
#undef hako_convert_pdu2cpp_array_string_varray
#undef hako_convert_cpp2pdu_array_string_varray

#include "hakoniwa/pdu/converter/common.hpp"
#include "hakoniwa/pdu/converter/nav_msgs/odometry.hpp"
#include "hakoniwa/pdu/converter/sensor_msgs/imu.hpp"
#include "hakoniwa/pdu/converter/sensor_msgs/joint_state.hpp"

namespace tb3 {
namespace {

namespace converter = hako::robots::pdu::converter;
namespace msgs = hako::pdu::msgs;
namespace robots = hako::robots;

constexpr std::int64_t LOG_STEPS = 500;  // demo.py reads these logs
constexpr char BASE_POSE[] = "base_link_pos";
constexpr std::size_t MAX_MESSAGE = 4096;
constexpr double NS = 1e9;

// An axis of the gamepad without the dead zone, from -1 to 1. The same as in
// game_controller_operation.hpp of hakoniwa-mujoco-robots, which needs the
// endpoint of Hakoniwa.
double axis(double value, double deadzone) {
  value = std::clamp(value, -1.0, 1.0);
  const double threshold = std::clamp(deadzone, 0.0, 0.95);
  const double size = std::max(0.0, std::abs(value) - threshold) / (1.0 - threshold);
  return std::copysign(size, value);
}

template <typename Converter, typename Message>
std::vector<char> encode(Message message) {
  std::vector<char> bytes(MAX_MESSAGE);
  const int size = Converter().cpp2pdu(message, bytes.data(), static_cast<int>(bytes.size()));
  bytes.resize(std::max(size, 0));
  return bytes;
}

std::string pdu_name(const std::string& config) {
  std::string name, error;
  if (!robots::config::ReadPduNameFromConfig(config, name, &error)) {
    throw std::runtime_error(error);
  }
  return name;
}

}  // namespace

struct Simulation::Impl {
  std::shared_ptr<robots::physics::impl::WorldImpl> world =
      std::make_shared<robots::physics::impl::WorldImpl>();
  robots::tb3::Tb3RuntimeConfig config;
  std::unique_ptr<robots::tb3::Tb3Robot> robot;
  robots::tb3::Tb3Command command;
  std::string odometry_body;
  std::string imu_name, joint_states_name, odometry_name;
  std::int64_t steps = 0;
  std::int64_t timestep = 0;  // ns

  std::optional<robots::sensor::ImuFrame> imu;
  std::optional<robots::sensor::JointStateFrame> joint_states;
  std::optional<robots::sensor::OdometryFrame> odometry;
};

Simulation::Simulation(const std::string& path) : impl_(std::make_unique<Impl>()) {
  auto& s = *impl_;
  robots::config::AssetManifest manifest;
  std::string error;
  if (!robots::config::LoadAssetManifestFromJson(path, manifest, &error)) {
    throw std::runtime_error(error);
  }
  s.config = robots::tb3::LoadTb3RuntimeConfig(manifest);
  s.imu_name = pdu_name(s.config.imu_config);
  s.joint_states_name = pdu_name(s.config.joint_state_config);
  s.odometry_name = pdu_name(s.config.odom_config);
  s.world->loadModel(manifest.model);
  s.timestep = std::llround(s.world->getModel()->opt.timestep * NS);
  s.robot = std::make_unique<robots::tb3::Tb3Robot>(s.world, s.config);
  if (!s.robot->Initialize(&error)) {
    throw std::runtime_error(error);
  }
  robots::sensor::OdometryPublisher odometry(s.world);
  odometry.LoadConfig(s.config.odom_config);
  s.odometry_body = odometry.GetConfig().source_body;
}

Simulation::~Simulation() {
  // WorldImpl does not free them
  auto* data = impl_->world->getData();
  auto* model = impl_->world->getModel();
  impl_->robot.reset();
  mj_deleteData(data);
  mj_deleteModel(model);
}

void Simulation::command(const char* pdu, std::size_t size) {
  // Nobody has sent a command yet
  if (hako_pdu_classify_metadata(pdu, size) != HAKO_PDU_METADATA_VALID) {
    return;
  }
  HakoCpp_GameControllerOperation pad{};
  std::vector<char> copy(pdu, pdu + size);
  if (!msgs::hako_msgs::GameControllerOperation().pdu2cpp(copy.data(), pad) || pad.axis.size() < 4) {
    return;
  }
  const auto& c = impl_->config;
  impl_->command.linear_velocity = -axis(pad.axis[3], c.command_deadzone) * c.max_linear_velocity;
  impl_->command.yaw_rate = -axis(pad.axis[0], c.command_deadzone) * c.max_yaw_rate;
}

void Simulation::step() {
  auto& s = *impl_;
  s.robot->ApplyCommand(s.command);
  s.robot->Step();
  const double step_s = s.timestep / NS;
  const double time_s = s.steps * s.timestep / NS;
  // Every step asks every sensor, because they count the time themselves
  robots::sensor::ImuFrame imu;
  if (s.robot->MaybeBuildImu(step_s, time_s, imu)) {
    s.imu = std::move(imu);
  }
  robots::sensor::JointStateFrame joint_states;
  if (s.robot->MaybeBuildJointState(step_s, time_s, joint_states)) {
    s.joint_states = std::move(joint_states);
  }
  robots::sensor::OdometryFrame odometry;
  if (s.robot->MaybeBuildOdometry(step_s, time_s, odometry)) {
    s.odometry = std::move(odometry);
  }
  if (s.steps % LOG_STEPS == 0) {
    s.robot->EmitDebugLog(static_cast<int>(s.steps));
  }
  ++s.steps;
}

std::int64_t Simulation::time() const {
  return std::max<std::int64_t>(0, impl_->steps - 1) * impl_->timestep;
}

std::int64_t Simulation::timestep() const { return impl_->timestep; }

Pose Simulation::pose(const std::string& body) const {
  const int id = mj_name2id(impl_->world->getModel(), mjOBJ_BODY, body.c_str());
  if (id < 0) {
    throw std::runtime_error("no body in the model: " + body);
  }
  const mjData* data = impl_->world->getData();
  Pose pose;
  std::copy_n(data->xpos + 3 * id, 3, pose.position.begin());
  std::copy_n(data->xmat + 9 * id, 9, pose.rotation.begin());
  return pose;
}

const std::string& Simulation::odometry_body() const { return impl_->odometry_body; }

std::vector<std::string> Simulation::pdu_names() const {
  return {BASE_POSE, impl_->imu_name, impl_->joint_states_name, impl_->odometry_name};
}

std::map<std::string, std::vector<char>> Simulation::take_messages() {
  auto& s = *impl_;
  std::map<std::string, std::vector<char>> messages;
  messages[BASE_POSE] = encode<msgs::geometry_msgs::Twist>(
      converter::ToHakoTwistPose(s.robot->GetBasePosition(), s.robot->GetBaseEuler()));
  if (s.imu) {
    messages[s.imu_name] = encode<msgs::sensor_msgs::Imu>(converter::sensor_msgs::ToHakoPdu(*s.imu));
  }
  if (s.joint_states) {
    messages[s.joint_states_name] =
        encode<msgs::sensor_msgs::JointState>(converter::sensor_msgs::ToHakoPdu(*s.joint_states));
  }
  if (s.odometry) {
    messages[s.odometry_name] =
        encode<msgs::nav_msgs::Odometry>(converter::nav_msgs::ToHakoPdu(*s.odometry));
  }
  s.imu.reset();
  s.joint_states.reset();
  s.odometry.reset();
  return messages;
}

}  // namespace tb3
