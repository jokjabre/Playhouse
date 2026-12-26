#include "webrtc_session.hpp"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cstddef>
#include <cstdio>
#include <cstring>
#include <optional>
#include <sstream>
#include <thread>
#include <unordered_map>

#include <rtc/rtc.hpp>

namespace playhouse::stream {

namespace {

constexpr uint8_t kH264PayloadType = 96;
constexpr uint8_t kOpusPayloadType = 111;
constexpr uint32_t kVideoSsrc = 4201;
constexpr uint32_t kAudioSsrc = 4202;
constexpr uint16_t kWebRtcPortRangeBegin = 9484;
constexpr uint16_t kWebRtcPortRangeEnd = 9499;

struct OfferMediaPrefs {
  bool has_video = false;
  std::string video_mid = "video";
  uint8_t video_h264_pt = kH264PayloadType;
  std::optional<std::string> video_h264_fmtp;

  bool has_audio = false;
  std::string audio_mid = "audio";
  uint8_t audio_opus_pt = kOpusPayloadType;
};

std::string to_lower_copy(std::string s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return s;
}

std::string trim_cr(std::string s) {
  while (!s.empty() && (s.back() == '\r' || s.back() == ' ' || s.back() == '\t')) {
    s.pop_back();
  }
  return s;
}

OfferMediaPrefs parse_offer_media_prefs(const std::string& sdp) {
  OfferMediaPrefs prefs;
  std::istringstream iss(sdp);
  std::string line;
  enum class Section { None, Video, Audio, Other };
  Section section = Section::None;

  std::vector<int> h264_pts;
  std::unordered_map<int, std::string> video_fmtp;
  bool video_mid_set = false;
  bool audio_mid_set = false;
  bool opus_pt_set = false;

  while (std::getline(iss, line)) {
    line = trim_cr(std::move(line));
    if (line.rfind("m=", 0) == 0) {
      if (line.rfind("m=video ", 0) == 0 && !prefs.has_video) {
        section = Section::Video;
        prefs.has_video = true;
      } else if (line.rfind("m=audio ", 0) == 0 && !prefs.has_audio) {
        section = Section::Audio;
        prefs.has_audio = true;
      } else {
        section = Section::Other;
      }
      continue;
    }

    if (section == Section::Video) {
      if (!video_mid_set && line.rfind("a=mid:", 0) == 0) {
        const std::string mid = line.substr(6);
        if (!mid.empty()) {
          prefs.video_mid = mid;
          video_mid_set = true;
        }
      } else if (line.rfind("a=rtpmap:", 0) == 0) {
        const size_t sp = line.find(' ', 9);
        if (sp != std::string::npos) {
          const int pt = std::atoi(line.substr(9, sp - 9).c_str());
          const std::string enc = to_lower_copy(line.substr(sp + 1));
          if (pt >= 0 && pt <= 127 && enc.rfind("h264/90000", 0) == 0) {
            h264_pts.push_back(pt);
          }
        }
      } else if (line.rfind("a=fmtp:", 0) == 0) {
        const size_t sp = line.find(' ', 7);
        if (sp != std::string::npos) {
          const int pt = std::atoi(line.substr(7, sp - 7).c_str());
          video_fmtp[pt] = line.substr(sp + 1);
        }
      }
    } else if (section == Section::Audio) {
      if (!audio_mid_set && line.rfind("a=mid:", 0) == 0) {
        const std::string mid = line.substr(6);
        if (!mid.empty()) {
          prefs.audio_mid = mid;
          audio_mid_set = true;
        }
      } else if (!opus_pt_set && line.rfind("a=rtpmap:", 0) == 0) {
        const size_t sp = line.find(' ', 9);
        if (sp != std::string::npos) {
          const int pt = std::atoi(line.substr(9, sp - 9).c_str());
          const std::string enc = to_lower_copy(line.substr(sp + 1));
          if (pt >= 0 && pt <= 127 && enc.rfind("opus/48000", 0) == 0) {
            prefs.audio_opus_pt = static_cast<uint8_t>(pt);
            opus_pt_set = true;
          }
        }
      }
    }
  }

  if (!h264_pts.empty()) {
    int chosen_pt = h264_pts.front();
    int best_score = -1;
    for (int pt : h264_pts) {
      int score = 0;
      auto it = video_fmtp.find(pt);
      if (it != video_fmtp.end()) {
        const std::string f = to_lower_copy(it->second);
        if (f.find("packetization-mode=1") != std::string::npos) score += 10;
        if (f.find("profile-level-id=42e0") != std::string::npos) {
          score += 5;
        } else if (f.find("profile-level-id=4200") != std::string::npos) {
          score += 4;
        } else if (f.find("profile-level-id=4d00") != std::string::npos) {
          score += 2;
        }
      }
      if (score > best_score) {
        best_score = score;
        chosen_pt = pt;
      }
    }
    prefs.video_h264_pt = static_cast<uint8_t>(chosen_pt);
    auto it = video_fmtp.find(chosen_pt);
    if (it != video_fmtp.end() && !it->second.empty()) {
      prefs.video_h264_fmtp = it->second;
    }
  }

  return prefs;
}

int64_t now_ms() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::steady_clock::now().time_since_epoch())
      .count();
}

std::string format_candidate_json(const std::string& candidate, const std::string& mid) {
  std::ostringstream oss;
  oss << "{\"candidate\":\"" << json_escape(candidate)
      << "\",\"sdpMid\":\"" << json_escape(mid)
      << "\",\"sdpMLineIndex\":0}";
  return oss.str();
}

bool is_mdns_local_candidate(const std::string& candidate) {
  return candidate.find(".local") != std::string::npos;
}

std::string extract_ipv4_from_candidate(const std::string& candidate) {
  // Format: "candidate:... <component> <proto> <priority> <ip> <port> typ ..."
  std::istringstream iss(candidate);
  std::string tok;
  for (int i = 0; i < 5; ++i) {
    if (!(iss >> tok)) return "";
  }
  if (tok.find('.') != std::string::npos && tok.find(':') == std::string::npos) {
    return tok;
  }
  return "";
}

} // namespace

WebRtcSession::~WebRtcSession() {
  close_active_session();
}

void WebRtcSession::set_callbacks(SessionCallbacks callbacks) {
  std::lock_guard<std::mutex> lock(mutex_);
  callbacks_ = std::move(callbacks);
}

OfferResult WebRtcSession::handle_offer(const OfferRequest& req) {
  OfferResult result;
  if (req.sdp.empty()) {
    result.error = "missing-sdp";
    return result;
  }

  std::shared_ptr<rtc::PeerConnection> pc;
  std::string token;
  bool should_notify_disconnect = false;
  SessionCallbacks cbs;
  DetachedSession old_session;
  const OfferMediaPrefs prefs = parse_offer_media_prefs(req.sdp);

  {
    std::lock_guard<std::mutex> lock(mutex_);
    const bool has_other_viewer =
        pc_ != nullptr && !viewer_id_.empty() && req.viewer_id != viewer_id_;
    if (has_other_viewer && !(allow_replace_.load() && req.replace)) {
      result.busy_conflict = true;
      result.error = "busy";
      return result;
    }
    cbs = callbacks_;
    should_notify_disconnect = (pc_ != nullptr && connected_);
    old_session = detach_session_locked();
  }

  // Close previous PeerConnection outside mutex_ to prevent callback deadlocks.
  close_detached(std::move(old_session));
  if (should_notify_disconnect && cbs.on_viewer_disconnected) {
    cbs.on_viewer_disconnected();
  }

  std::fprintf(stderr,
               "[playhouse_stream] offer from '%s' (%s): video(has=%d mid=%s pt=%u) audio(has=%d mid=%s pt=%u)\n",
               req.viewer_name.c_str(), req.viewer_id.c_str(),
               prefs.has_video ? 1 : 0, prefs.video_mid.c_str(),
               static_cast<unsigned>(prefs.video_h264_pt),
               prefs.has_audio ? 1 : 0, prefs.audio_mid.c_str(),
               static_cast<unsigned>(prefs.audio_opus_pt));
  std::fflush(stderr);

  {
    std::lock_guard<std::mutex> lock(mutex_);
    token = generate_session_token(session_nonce_.fetch_add(1));
    session_token_ = token;
    viewer_id_ = req.viewer_id;
    viewer_name_ = req.viewer_name;
    viewer_ip_.clear();
    answer_sdp_.clear();
    local_candidates_json_.clear();
    bytes_sent_ = 0;
    last_bitrate_bytes_ = 0;
    last_bitrate_ts_ms_ = now_ms();
    bitrate_kbps_ = 0;
    rtt_ms_ = -1;
    logged_first_video_pkt_.store(false);

    rtc::Configuration cfg;
    // LAN-first: omit STUN so real IPv4 host candidates are gathered directly.
    cfg.iceServers.clear();
    cfg.disableAutoNegotiation = true;
    cfg.portRangeBegin = kWebRtcPortRangeBegin;
    cfg.portRangeEnd = kWebRtcPortRangeEnd;

    pc = std::make_shared<rtc::PeerConnection>(cfg);
    pc_ = pc;

    // 1) H.264 Video track (SendOnly) matching offer mid & payload type
    if (prefs.has_video) {
      rtc::Description::Video video_media(prefs.video_mid, rtc::Description::Direction::SendOnly);
      if (prefs.video_h264_fmtp.has_value()) {
        video_media.addH264Codec(prefs.video_h264_pt, prefs.video_h264_fmtp);
      } else {
        video_media.addH264Codec(prefs.video_h264_pt);
      }
      video_media.addSSRC(kVideoSsrc, "playhouse-video", "playhouse", "playhouse-video");
      video_track_ = pc->addTrack(video_media);

      video_rtp_cfg_ = std::make_shared<rtc::RtpPacketizationConfig>(
          kVideoSsrc, "playhouse-video", prefs.video_h264_pt,
          rtc::H264RtpPacketizer::defaultClockRate);
      auto h264_pack = std::make_shared<rtc::H264RtpPacketizer>(
          rtc::NalUnit::Separator::StartSequence, video_rtp_cfg_);
      h264_pack->addToChain(std::make_shared<rtc::RtcpSrReporter>(video_rtp_cfg_));
      h264_pack->addToChain(std::make_shared<rtc::RtcpNackResponder>());
      h264_pack->addToChain(std::make_shared<rtc::PliHandler>([this]() {
        SessionCallbacks local_cbs;
        {
          std::lock_guard<std::mutex> g(mutex_);
          local_cbs = callbacks_;
        }
        if (local_cbs.on_keyframe_requested) local_cbs.on_keyframe_requested();
      }));
      video_track_->setMediaHandler(h264_pack);
      video_track_->onOpen([this]() {
        std::fprintf(stderr, "[playhouse_stream] video track opened\n");
        std::fflush(stderr);
        SessionCallbacks local_cbs;
        {
          std::lock_guard<std::mutex> g(mutex_);
          local_cbs = callbacks_;
        }
        if (local_cbs.on_keyframe_requested) local_cbs.on_keyframe_requested();
      });
    }

    // 2) Opus Audio track (SendOnly) matching offer mid & payload type
    if (prefs.has_audio) {
      rtc::Description::Audio audio_media(prefs.audio_mid, rtc::Description::Direction::SendOnly);
      audio_media.addOpusCodec(prefs.audio_opus_pt);
      audio_media.addSSRC(kAudioSsrc, "playhouse-audio", "playhouse", "playhouse-audio");
      audio_track_ = pc->addTrack(audio_media);

      audio_rtp_cfg_ = std::make_shared<rtc::RtpPacketizationConfig>(
          kAudioSsrc, "playhouse-audio", prefs.audio_opus_pt,
          rtc::OpusRtpPacketizer::DefaultClockRate);
      auto opus_pack = std::make_shared<rtc::OpusRtpPacketizer>(audio_rtp_cfg_);
      opus_pack->addToChain(std::make_shared<rtc::RtcpSrReporter>(audio_rtp_cfg_));
      audio_track_->setMediaHandler(opus_pack);
      audio_track_->onOpen([]() {
        std::fprintf(stderr, "[playhouse_stream] audio track opened\n");
        std::fflush(stderr);
      });
    }

    // 3) PeerConnection callbacks
    pc->onLocalCandidate([this, token](rtc::Candidate cand) {
      const std::string c_str = std::string(cand);
      // Drop .local mDNS-obfuscated candidates so 32-bit Android connects via raw LAN IPv4.
      if (is_mdns_local_candidate(c_str)) return;
      std::lock_guard<std::mutex> g(mutex_);
      if (session_token_ != token) return;
      local_candidates_json_.push_back(format_candidate_json(c_str, cand.mid()));
    });

    pc->onLocalDescription([this, token](rtc::Description desc) {
      std::lock_guard<std::mutex> g(mutex_);
      if (session_token_ != token) return;
      answer_sdp_ = std::string(desc);
    });

    pc->onDataChannel([this, token](std::shared_ptr<rtc::DataChannel> dc) {
      std::lock_guard<std::mutex> g(mutex_);
      if (session_token_ != token) return;
      attach_datachannel_handlers(dc);
    });

    pc->onStateChange([this, token](rtc::PeerConnection::State state) {
      std::fprintf(stderr, "[playhouse_stream] peer state -> %d\n", static_cast<int>(state));
      std::fflush(stderr);
      SessionCallbacks local_cbs;
      std::string ip, vid, vname;
      bool fire_connect = false;
      bool fire_disconnect = false;
      {
        std::lock_guard<std::mutex> g(mutex_);
        if (session_token_ != token) return;
        local_cbs = callbacks_;
        if (state == rtc::PeerConnection::State::Connected && !connected_) {
          connected_ = true;
          ip = viewer_ip_;
          vid = viewer_id_;
          vname = viewer_name_;
          fire_connect = true;
        } else if ((state == rtc::PeerConnection::State::Disconnected ||
                    state == rtc::PeerConnection::State::Failed ||
                    state == rtc::PeerConnection::State::Closed) &&
                   connected_) {
          connected_ = false;
          fire_disconnect = true;
        }
      }
      if (fire_connect) {
        if (local_cbs.on_keyframe_requested) local_cbs.on_keyframe_requested();
        if (local_cbs.on_viewer_connected) local_cbs.on_viewer_connected(ip, vid, vname);
      } else if (fire_disconnect) {
        if (local_cbs.on_viewer_disconnected) local_cbs.on_viewer_disconnected();
      }
    });
  }

  try {
    pc->setRemoteDescription(rtc::Description(req.sdp, req.type));
    pc->setLocalDescription(rtc::Description::Type::Answer);
  } catch (const std::exception& ex) {
    DetachedSession failed_session;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (session_token_ == token) failed_session = detach_session_locked();
    }
    close_detached(std::move(failed_session));
    std::fprintf(stderr, "[playhouse_stream] sdp error: %s\n", ex.what());
    std::fflush(stderr);
    result.error = std::string("sdp-error:") + ex.what();
    return result;
  }

  // Wait briefly (up to 600 ms) for LAN host candidates to gather for fast 1-RTT signaling.
  const int64_t deadline = now_ms() + 600;
  while (now_ms() < deadline) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      if (session_token_ != token) break;
      if (!answer_sdp_.empty() && !local_candidates_json_.empty() &&
          pc->gatheringState() == rtc::PeerConnection::GatheringState::Complete) {
        break;
      }
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(15));
  }

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (session_token_ != token) {
      result.busy_conflict = true;
      result.error = "replaced";
      return result;
    }
    result.ok = !answer_sdp_.empty();
    result.session_token = session_token_;
    result.answer_sdp = answer_sdp_;
    result.ice_candidates_json = local_candidates_json_;
    if (!result.ok) {
      result.error = "answer-timeout";
    }
  }

  if (cbs.on_keyframe_requested) {
    cbs.on_keyframe_requested();
  }
  return result;
}

bool WebRtcSession::add_remote_ice(const std::string& session_token, const std::string& candidate,
                                   const std::string& sdp_mid, int /*sdp_mline_index*/,
                                   bool& token_mismatch) {
  token_mismatch = false;
  std::shared_ptr<rtc::PeerConnection> pc;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (session_token_.empty() || session_token != session_token_ || !pc_) {
      token_mismatch = true;
      return false;
    }
    pc = pc_;
    const std::string ip = extract_ipv4_from_candidate(candidate);
    if (!ip.empty() && viewer_ip_.empty()) {
      viewer_ip_ = ip;
    }
  }
  try {
    pc->addRemoteCandidate(rtc::Candidate(candidate, sdp_mid));
    return true;
  } catch (...) {
    return false;
  }
}

bool WebRtcSession::get_answer_state(const std::string& session_token, std::string& out_answer_sdp,
                                     std::vector<std::string>& out_candidates_json,
                                     bool& token_mismatch) const {
  token_mismatch = false;
  std::lock_guard<std::mutex> lock(mutex_);
  if (session_token_.empty() || session_token != session_token_) {
    token_mismatch = true;
    return false;
  }
  out_answer_sdp = answer_sdp_;
  out_candidates_json = local_candidates_json_;
  return !out_answer_sdp.empty();
}

bool WebRtcSession::validate_session_token(const std::string& session_token) const {
  std::lock_guard<std::mutex> lock(mutex_);
  return !session_token_.empty() && session_token == session_token_;
}

void WebRtcSession::send_video_annex_b(const uint8_t* data, size_t size, int64_t pts_us) {
  if (!data || size == 0) return;
  std::shared_ptr<rtc::Track> track;
  std::shared_ptr<rtc::RtpPacketizationConfig> cfg;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    track = video_track_;
    cfg = video_rtp_cfg_;
  }
  if (!track || !cfg || !track->isOpen()) return;

  cfg->timestamp = static_cast<uint32_t>((pts_us * rtc::H264RtpPacketizer::defaultClockRate) / 1'000'000LL);
  const auto* bytes = reinterpret_cast<const std::byte*>(data);
  try {
    track->send(bytes, size);
    if (!logged_first_video_pkt_.exchange(true)) {
      std::fprintf(stderr, "[playhouse_stream] sent first video frame (%zu bytes)\n", size);
      std::fflush(stderr);
    }
    std::lock_guard<std::mutex> lock(mutex_);
    bytes_sent_ += size;
    const int64_t t = now_ms();
    if (t - last_bitrate_ts_ms_ >= 1000) {
      const double dt_s = std::max(0.1, static_cast<double>(t - last_bitrate_ts_ms_) / 1000.0);
      bitrate_kbps_ = static_cast<int>(((bytes_sent_ - last_bitrate_bytes_) * 8.0) / dt_s / 1000.0);
      last_bitrate_bytes_ = bytes_sent_;
      last_bitrate_ts_ms_ = t;
    }
  } catch (...) {
    // Ignore transient send errors while tearing down.
  }
}

void WebRtcSession::send_audio_opus(const uint8_t* data, size_t size, int64_t pts_us) {
  if (!data || size == 0) return;
  std::shared_ptr<rtc::Track> track;
  std::shared_ptr<rtc::RtpPacketizationConfig> cfg;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    track = audio_track_;
    cfg = audio_rtp_cfg_;
  }
  if (!track || !cfg || !track->isOpen()) return;

  cfg->timestamp = static_cast<uint32_t>(
      (pts_us * rtc::OpusRtpPacketizer::DefaultClockRate) / 1'000'000LL);
  const auto* bytes = reinterpret_cast<const std::byte*>(data);
  try {
    track->send(bytes, size);
  } catch (...) {
    // Ignore transient send errors while tearing down.
  }
}

void WebRtcSession::close_active_session() {
  SessionCallbacks cbs;
  bool was_connected = false;
  DetachedSession detached;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    cbs = callbacks_;
    was_connected = connected_;
    detached = detach_session_locked();
  }
  close_detached(std::move(detached));
  if (was_connected && cbs.on_viewer_disconnected) {
    cbs.on_viewer_disconnected();
  }
}

bool WebRtcSession::is_busy() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return pc_ != nullptr;
}

SessionStats WebRtcSession::get_stats() const {
  std::lock_guard<std::mutex> lock(mutex_);
  SessionStats s;
  s.connected = connected_;
  s.viewer_ip = viewer_ip_;
  s.bytes_sent = bytes_sent_;
  s.bitrate_kbps = bitrate_kbps_;
  s.rtt_ms = rtt_ms_;
  return s;
}

WebRtcSession::DetachedSession WebRtcSession::detach_session_locked() {
  DetachedSession d;
  d.control_dc = std::move(control_dc_);
  d.drive_dc = std::move(drive_dc_);
  d.video_track = std::move(video_track_);
  d.audio_track = std::move(audio_track_);
  d.video_rtp_cfg = std::move(video_rtp_cfg_);
  d.audio_rtp_cfg = std::move(audio_rtp_cfg_);
  d.pc = std::move(pc_);
  session_token_.clear();
  viewer_id_.clear();
  viewer_name_.clear();
  viewer_ip_.clear();
  answer_sdp_.clear();
  local_candidates_json_.clear();
  connected_ = false;
  logged_first_video_pkt_.store(false);
  return d;
}

void WebRtcSession::close_detached(DetachedSession&& d) {
  if (d.control_dc) {
    d.control_dc->resetCallbacks();
    d.control_dc->close();
    d.control_dc.reset();
  }
  if (d.drive_dc) {
    d.drive_dc->resetCallbacks();
    d.drive_dc->close();
    d.drive_dc.reset();
  }
  if (d.video_track) {
    d.video_track->resetCallbacks();
    d.video_track.reset();
  }
  if (d.audio_track) {
    d.audio_track->resetCallbacks();
    d.audio_track.reset();
  }
  d.video_rtp_cfg.reset();
  d.audio_rtp_cfg.reset();
  if (d.pc) {
    d.pc->resetCallbacks();
    d.pc->close();
    d.pc.reset();
  }
}

void WebRtcSession::attach_datachannel_handlers(const std::shared_ptr<rtc::DataChannel>& dc) {
  const std::string label = dc->label();
  if (label == "control") {
    control_dc_ = dc;
    dc->onMessage([this](auto data) {
      if (!std::holds_alternative<std::string>(data)) return;
      const auto msg = parse_control_message_json(std::get<std::string>(data));
      if (!msg.has_value()) return;
      SessionCallbacks local_cbs;
      {
        std::lock_guard<std::mutex> g(mutex_);
        local_cbs = callbacks_;
      }
      if (local_cbs.on_control) local_cbs.on_control(*msg);
    });
  } else if (label == "drive") {
    drive_dc_ = dc;
    dc->onMessage([this](auto data) {
      if (!std::holds_alternative<std::string>(data)) return;
      const auto msg = parse_drive_message_json(std::get<std::string>(data));
      if (!msg.has_value()) return;
      SessionCallbacks local_cbs;
      {
        std::lock_guard<std::mutex> g(mutex_);
        local_cbs = callbacks_;
      }
      if (local_cbs.on_drive) local_cbs.on_drive(*msg);
    });
  }
}

} // namespace playhouse::stream
