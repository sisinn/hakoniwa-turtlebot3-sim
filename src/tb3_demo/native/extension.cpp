// MuJoCo with the TurtleBot3 as a class of Godot: see simulation.hpp.
#include <cstring>
#include <exception>
#include <memory>
#include <string>

#include <gdextension_interface.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/typed_array.hpp>

#include "simulation.hpp"

using namespace godot;

// All poses are in the axes of ROS and MuJoCo: x is forward, y is left, z is up.
class Tb3Mujoco : public RefCounted {
  GDCLASS(Tb3Mujoco, RefCounted)

 public:
  // Returns the error, or an empty text
  String load(const String &manifest) {
    try {
      simulation_ = std::make_unique<tb3::Simulation>(manifest.utf8().get_data());
    } catch (const std::exception &error) {
      return String::utf8(error.what());
    }
    return String();
  }

  void command(const PackedByteArray &pdu) {
    ERR_FAIL_NULL(simulation_);
    simulation_->command(reinterpret_cast<const char *>(pdu.ptr()), pdu.size());
  }

  // Simulates until the given time. get_times() and get_poses() then have every
  // step of this call: the time in ns, and the pose of the body of odom.
  void step_until(int64_t time_usec) {
    ERR_FAIL_NULL(simulation_);
    times_.clear();
    poses_.clear();
    const String body = String::utf8(simulation_->odometry_body().c_str());
    while ((steps_ + 1) * simulation_->timestep() <= time_usec * 1000) {
      simulation_->step();
      ++steps_;
      times_.push_back(simulation_->time());
      poses_.push_back(get_body_pose(body));
    }
  }

  PackedInt64Array get_times() const { return times_; }
  TypedArray<Transform3D> get_poses() const { return poses_; }

  Transform3D get_body_pose(const String &body) const {
    ERR_FAIL_NULL_V(simulation_, Transform3D());
    tb3::Pose pose;
    try {
      pose = simulation_->pose(body.utf8().get_data());
    } catch (const std::exception &error) {
      ERR_FAIL_V_MSG(Transform3D(), String::utf8(error.what()));
    }
    const auto &r = pose.rotation;
    const auto &p = pose.position;
    return Transform3D(Basis(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]),
                       Vector3(p[0], p[1], p[2]));
  }

  // The names of all messages that take_messages() can have
  PackedStringArray get_pdu_names() const {
    PackedStringArray names;
    ERR_FAIL_NULL_V(simulation_, names);
    for (const auto &name : simulation_->pdu_names()) {
      names.push_back(String::utf8(name.c_str()));
    }
    return names;
  }

  // The newest message of each sensor since the last call: PDU name and bytes
  Dictionary take_messages() {
    Dictionary result;
    ERR_FAIL_NULL_V(simulation_, result);
    for (const auto &[name, bytes] : simulation_->take_messages()) {
      PackedByteArray payload;
      payload.resize(bytes.size());
      std::memcpy(payload.ptrw(), bytes.data(), bytes.size());
      result[String::utf8(name.c_str())] = payload;
    }
    return result;
  }

 protected:
  static void _bind_methods() {
    ClassDB::bind_method(D_METHOD("load", "manifest"), &Tb3Mujoco::load);
    ClassDB::bind_method(D_METHOD("command", "pdu"), &Tb3Mujoco::command);
    ClassDB::bind_method(D_METHOD("step_until", "time_usec"), &Tb3Mujoco::step_until);
    ClassDB::bind_method(D_METHOD("get_times"), &Tb3Mujoco::get_times);
    ClassDB::bind_method(D_METHOD("get_poses"), &Tb3Mujoco::get_poses);
    ClassDB::bind_method(D_METHOD("get_body_pose", "body"), &Tb3Mujoco::get_body_pose);
    ClassDB::bind_method(D_METHOD("get_pdu_names"), &Tb3Mujoco::get_pdu_names);
    ClassDB::bind_method(D_METHOD("take_messages"), &Tb3Mujoco::take_messages);
  }

 private:
  std::unique_ptr<tb3::Simulation> simulation_;
  int64_t steps_ = 0;
  PackedInt64Array times_;
  TypedArray<Transform3D> poses_;
};

extern "C" GDExtensionBool GDE_EXPORT tb3_mujoco_init(
    GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
    GDExtensionInitialization *initialization) {
  GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
  init.register_initializer([](ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
      GDREGISTER_CLASS(Tb3Mujoco);
    }
  });
  init.register_terminator([](ModuleInitializationLevel) {});
  init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
  return init.init();
}
