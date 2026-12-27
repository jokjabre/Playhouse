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

#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>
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
  void submit_offer_async(const String& offer_id, const Dictionary& offer);
  Dictionary add_remote_ice(const String& session_token, const String& candidate,
                            const String& sdp_mid, int sdp_mline_index);
  Dictionary get_stats() const;

 protected:
  static void _bind_methods();

 private:
  struct PendingOffer {
    std::string offer_id;
    playhouse::stream::OfferRequest req;
  };

  struct PendingEvent {
    enum class Kind {
      ViewerConnected,
      ViewerDisconnected,
      Control,
      Drive,
      OfferAnswered,
    };
    Kind kind = Kind::Control;
    std::string viewer_ip;
    std::string viewer_id;
    std::string viewer_name;
    std::string action;
    playhouse::stream::DriveMessage drive{};
    std::string offer_id;
    std::string preset;
    playhouse::stream::OfferResult offer_result{};
  };

  void signaling_worker_loop();
  void stop_signaling_worker();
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

  std::mutex signaling_mutex_;
  std::condition_variable signaling_cv_;
  std::deque<PendingOffer> pending_offers_;
  bool signaling_stop_ = false;
  std::thread signaling_thread_;
};

} // namespace godot
