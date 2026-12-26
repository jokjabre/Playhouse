#pragma once

#include "audio_encoder.hpp"
#include "http_signal_server.hpp"
#include "lan_discovery.hpp"
#include "stream_protocol_core.hpp"
#include "video_encoder.hpp"
#include "webrtc_session.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <mutex>
#include <vector>

namespace godot {

class PlayhouseStreamServer : public Node {
  GDCLASS(PlayhouseStreamServer, Node)

 public:
  PlayhouseStreamServer();
  ~PlayhouseStreamServer() override;

  void _process(double delta) override;

  bool start(const Dictionary& config);
  void stop();
  bool is_running() const;

  void push_rgba_frame(const PackedByteArray& rgba, int width, int height, int64_t pts_us);
  void push_bgra_frame(const PackedByteArray& bgra, int width, int height, int64_t pts_us);
  void push_audio_pcm(const PackedFloat32Array& stereo_f32, int sample_rate);
  void set_quality_preset(const String& preset);
  Dictionary get_stats() const;

 protected:
  static void _bind_methods();

 private:
  struct PendingEvent {
    enum class Kind {
      ViewerConnected,
      ViewerDisconnected,
      Control,
      Drive,
    };
    Kind kind = Kind::Control;
    std::string viewer_ip;
    std::string viewer_id;
    std::string viewer_name;
    std::string action;
    playhouse::stream::DriveMessage drive{};
  };

  void enqueue_event(PendingEvent ev);
  playhouse::stream::BeaconInfo build_beacon_info() const;
  std::string build_info_json() const;

  bool running_ = false;
  playhouse::stream::HostConfig config_;
  playhouse::stream::VideoEncoder video_encoder_;
  playhouse::stream::AudioEncoder audio_encoder_;
  playhouse::stream::WebRtcSession webrtc_;
  playhouse::stream::HttpSignalServer http_server_;
  playhouse::stream::LanDiscovery discovery_;

  mutable std::mutex events_mutex_;
  std::vector<PendingEvent> pending_events_;
};

} // namespace godot
