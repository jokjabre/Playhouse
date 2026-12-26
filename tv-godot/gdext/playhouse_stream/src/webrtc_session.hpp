#pragma once

#include "stream_protocol_core.hpp"

#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

namespace rtc {
class PeerConnection;
class Track;
class DataChannel;
class RtpPacketizationConfig;
class RtcpSrReporter;
} // namespace rtc

namespace playhouse::stream {

struct OfferRequest {
  std::string viewer_id;
  std::string viewer_name;
  std::string sdp;
  std::string type = "offer";
  std::string preset;
  bool replace = true;
};

struct OfferResult {
  bool ok = false;
  bool busy_conflict = false;
  std::string error;
  std::string session_token;
  std::string answer_sdp;
  std::vector<std::string> ice_candidates_json;
};

struct SessionCallbacks {
  std::function<void(const std::string& viewer_ip, const std::string& viewer_id,
                     const std::string& viewer_name)> on_viewer_connected;
  std::function<void()> on_viewer_disconnected;
  std::function<void(const ControlMessage& msg)> on_control;
  std::function<void(const DriveMessage& msg)> on_drive;
  std::function<void()> on_keyframe_requested;
};

struct SessionStats {
  bool connected = false;
  std::string viewer_ip;
  int rtt_ms = -1;
  uint64_t bytes_sent = 0;
  int bitrate_kbps = 0;
};

class WebRtcSession {
 public:
  WebRtcSession() = default;
  ~WebRtcSession();

  WebRtcSession(const WebRtcSession&) = delete;
  WebRtcSession& operator=(const WebRtcSession&) = delete;

  void set_callbacks(SessionCallbacks callbacks);
  void set_allow_replace(bool allow) { allow_replace_.store(allow); }

  OfferResult handle_offer(const OfferRequest& req);
  bool add_remote_ice(const std::string& session_token, const std::string& candidate,
                      const std::string& sdp_mid, int sdp_mline_index, bool& token_mismatch);
  bool get_answer_state(const std::string& session_token, std::string& out_answer_sdp,
                        std::vector<std::string>& out_candidates_json, bool& token_mismatch) const;
  bool validate_session_token(const std::string& session_token) const;

  void send_video_annex_b(const uint8_t* data, size_t size, int64_t pts_us);
  void send_audio_opus(const uint8_t* data, size_t size, int64_t pts_us);

  void close_active_session();
  bool is_busy() const;
  SessionStats get_stats() const;

 private:
  struct DetachedSession {
    std::shared_ptr<rtc::PeerConnection> pc;
    std::shared_ptr<rtc::Track> video_track;
    std::shared_ptr<rtc::Track> audio_track;
    std::shared_ptr<rtc::DataChannel> control_dc;
    std::shared_ptr<rtc::DataChannel> drive_dc;
    std::shared_ptr<rtc::RtpPacketizationConfig> video_rtp_cfg;
    std::shared_ptr<rtc::RtpPacketizationConfig> audio_rtp_cfg;
  };

  DetachedSession detach_session_locked();
  static void close_detached(DetachedSession&& detached);
  void attach_datachannel_handlers(const std::shared_ptr<rtc::DataChannel>& dc);

  SessionCallbacks callbacks_;
  std::atomic<bool> allow_replace_{true};
  std::atomic<uint64_t> session_nonce_{1};
  std::atomic<bool> logged_first_video_pkt_{false};

  mutable std::mutex mutex_;
  std::shared_ptr<rtc::PeerConnection> pc_;
  std::shared_ptr<rtc::Track> video_track_;
  std::shared_ptr<rtc::Track> audio_track_;
  std::shared_ptr<rtc::DataChannel> control_dc_;
  std::shared_ptr<rtc::DataChannel> drive_dc_;
  std::shared_ptr<rtc::RtpPacketizationConfig> video_rtp_cfg_;
  std::shared_ptr<rtc::RtpPacketizationConfig> audio_rtp_cfg_;

  std::string session_token_;
  std::string viewer_id_;
  std::string viewer_name_;
  std::string viewer_ip_;
  std::string answer_sdp_;
  std::vector<std::string> local_candidates_json_;
  bool connected_ = false;
  uint64_t bytes_sent_ = 0;
  uint64_t last_bitrate_bytes_ = 0;
  int64_t last_bitrate_ts_ms_ = 0;
  int bitrate_kbps_ = 0;
  int rtt_ms_ = -1;
};

} // namespace playhouse::stream
