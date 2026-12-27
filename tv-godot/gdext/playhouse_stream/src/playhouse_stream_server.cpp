#include "playhouse_stream_server.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <sstream>

namespace godot {

using namespace playhouse::stream;

PlayhouseStreamServer::PlayhouseStreamServer() = default;

PlayhouseStreamServer::~PlayhouseStreamServer() {
  stop();
}

void PlayhouseStreamServer::_bind_methods() {
  ClassDB::bind_method(D_METHOD("start", "config"), &PlayhouseStreamServer::start);
  ClassDB::bind_method(D_METHOD("stop"), &PlayhouseStreamServer::stop);
  ClassDB::bind_method(D_METHOD("is_running"), &PlayhouseStreamServer::is_running);
  ClassDB::bind_method(D_METHOD("push_rgba_frame", "rgba", "width", "height", "pts_us"),
                       &PlayhouseStreamServer::push_rgba_frame);
  ClassDB::bind_method(D_METHOD("push_bgra_frame", "bgra", "width", "height", "pts_us"),
                       &PlayhouseStreamServer::push_bgra_frame);
  ClassDB::bind_method(D_METHOD("push_audio_pcm", "stereo_f32", "sample_rate"),
                       &PlayhouseStreamServer::push_audio_pcm);
  ClassDB::bind_method(D_METHOD("set_quality_preset", "preset"),
                       &PlayhouseStreamServer::set_quality_preset);
  ClassDB::bind_method(D_METHOD("submit_offer_async", "offer_id", "offer"),
                       &PlayhouseStreamServer::submit_offer_async);
  ClassDB::bind_method(
      D_METHOD("add_remote_ice", "session_token", "candidate", "sdp_mid", "sdp_mline_index"),
      &PlayhouseStreamServer::add_remote_ice);
  ClassDB::bind_method(D_METHOD("get_stats"), &PlayhouseStreamServer::get_stats);

  ADD_SIGNAL(MethodInfo("viewer_connected", PropertyInfo(Variant::DICTIONARY, "info")));
  ADD_SIGNAL(MethodInfo("viewer_disconnected"));
  ADD_SIGNAL(MethodInfo("control_received", PropertyInfo(Variant::STRING, "action")));
  ADD_SIGNAL(MethodInfo("drive_input_received",
                        PropertyInfo(Variant::FLOAT, "steer"),
                        PropertyInfo(Variant::FLOAT, "throttle"),
                        PropertyInfo(Variant::BOOL, "brake"),
                        PropertyInfo(Variant::FLOAT, "air_pitch")));
  ADD_SIGNAL(MethodInfo("offer_answered",
                        PropertyInfo(Variant::STRING, "offer_id"),
                        PropertyInfo(Variant::DICTIONARY, "result")));
}

void PlayhouseStreamServer::_process(double /*delta*/) {
  std::vector<PendingEvent> events;
  {
    std::lock_guard<std::mutex> lock(events_mutex_);
    if (pending_events_.empty()) return;
    events.swap(pending_events_);
  }

  for (const auto& ev : events) {
    switch (ev.kind) {
      case PendingEvent::Kind::ViewerConnected: {
        Dictionary info;
        info["viewerIp"] = String::utf8(ev.viewer_ip.c_str());
        info["viewerId"] = String::utf8(ev.viewer_id.c_str());
        info["viewerName"] = String::utf8(ev.viewer_name.c_str());
        emit_signal("viewer_connected", info);
        break;
      }
      case PendingEvent::Kind::ViewerDisconnected:
        emit_signal("viewer_disconnected");
        break;
      case PendingEvent::Kind::Control:
        emit_signal("control_received", String::utf8(ev.action.c_str()));
        break;
      case PendingEvent::Kind::Drive:
        emit_signal("drive_input_received", ev.drive.steer, ev.drive.throttle, ev.drive.brake,
                    ev.drive.air_pitch);
        break;
      case PendingEvent::Kind::OfferAnswered: {
        Dictionary result;
        result["ok"] = ev.offer_result.ok;
        result["busyConflict"] = ev.offer_result.busy_conflict;
        result["error"] = String::utf8(ev.offer_result.error.c_str());
        result["sessionToken"] = String::utf8(ev.offer_result.session_token.c_str());
        result["type"] = "answer";
        result["sdp"] = String::utf8(ev.offer_result.answer_sdp.c_str());
        result["preset"] = String::utf8(ev.preset.c_str());
        Array cands;
        for (const auto& cand_json : ev.offer_result.ice_candidates_json) {
          const std::string cand = json_get_string(cand_json, "candidate").value_or("");
          if (cand.empty()) continue;
          Dictionary cand_dict;
          cand_dict["candidate"] = String::utf8(cand.c_str());
          cand_dict["sdpMid"] =
              String::utf8(json_get_string(cand_json, "sdpMid").value_or("0").c_str());
          cand_dict["sdpMLineIndex"] =
              static_cast<int>(json_get_number(cand_json, "sdpMLineIndex").value_or(0));
          cands.push_back(cand_dict);
        }
        result["iceCandidates"] = cands;
        emit_signal("offer_answered", String::utf8(ev.offer_id.c_str()), result);
        break;
      }
    }
  }
}

bool PlayhouseStreamServer::start(const Dictionary& config) {
  stop();

  config_ = HostConfig{};
  if (config.has("hostId")) config_.host_id = String(config["hostId"]).utf8().get_data();
  if (config.has("name")) config_.name = String(config["name"]).utf8().get_data();
  if (config.has("httpPort")) config_.http_port = static_cast<uint16_t>(int(config["httpPort"]));
  if (config.has("discoveryPort")) {
    config_.discovery_port = static_cast<uint16_t>(int(config["discoveryPort"]));
  }
  config_.ws_port = 0;  // WS Studio bridge retired in Phase 2.
  if (config.has("preset")) {
    const std::string p = normalize_quality_preset(String(config["preset"]).utf8().get_data());
    if (!p.empty()) config_.preset = p;
  }
  if (config.has("staticDir")) config_.static_dir = String(config["staticDir"]).utf8().get_data();
  if (config.has("allowReplace")) config_.allow_replace = bool(config["allowReplace"]);

  webrtc_.set_allow_replace(config_.allow_replace);

  SessionCallbacks rtc_cbs;
  rtc_cbs.on_viewer_connected = [this](const std::string& ip, const std::string& vid,
                                       const std::string& vname) {
    PendingEvent ev;
    ev.kind = PendingEvent::Kind::ViewerConnected;
    ev.viewer_ip = ip;
    ev.viewer_id = vid;
    ev.viewer_name = vname;
    enqueue_event(std::move(ev));
  };
  rtc_cbs.on_viewer_disconnected = [this]() {
    PendingEvent ev;
    ev.kind = PendingEvent::Kind::ViewerDisconnected;
    enqueue_event(std::move(ev));
  };
  rtc_cbs.on_control = [this](const ControlMessage& msg) {
    if (msg.action == "preset" && !msg.preset.empty()) {
      video_encoder_.set_quality_preset(msg.preset);
    }
    PendingEvent ev;
    ev.kind = PendingEvent::Kind::Control;
    ev.action = msg.action;
    enqueue_event(std::move(ev));
  };
  rtc_cbs.on_drive = [this](const DriveMessage& msg) {
    PendingEvent ev;
    ev.kind = PendingEvent::Kind::Drive;
    ev.drive = msg;
    enqueue_event(std::move(ev));
  };
  rtc_cbs.on_keyframe_requested = [this]() { video_encoder_.request_keyframe(); };
  webrtc_.set_callbacks(std::move(rtc_cbs));

  if (!video_encoder_.start(config_.preset, [this](const EncodedVideoUnit& unit) {
        webrtc_.send_video_annex_b(unit.annex_b.data(), unit.annex_b.size(), unit.pts_us);
      })) {
    return false;
  }

  audio_encoder_.start([this](const EncodedAudioPacket& pkt) {
    webrtc_.send_audio_opus(pkt.opus.data(), pkt.opus.size(), pkt.pts_us);
  });

  SignalServerCallbacks http_cbs;
  http_cbs.get_info_json = [this]() { return build_info_json(); };
  http_cbs.handle_offer = [this](const OfferRequest& req) {
    if (!req.preset.empty()) {
      video_encoder_.set_quality_preset(req.preset);
    }
    OfferResult res = webrtc_.handle_offer(req);
    if (res.ok) video_encoder_.request_keyframe();
    return res;
  };
  http_cbs.add_ice = [this](const std::string& token, const std::string& cand,
                            const std::string& mid, int mline, bool& mismatch) {
    return webrtc_.add_remote_ice(token, cand, mid, mline, mismatch);
  };
  http_cbs.get_answer = [this](const std::string& token, std::string& sdp,
                               std::vector<std::string>& cands, bool& mismatch) {
    return webrtc_.get_answer_state(token, sdp, cands, mismatch);
  };
  http_cbs.set_preset = [this](const std::string& token, const std::string& preset,
                               bool& mismatch) -> std::string {
    if (!webrtc_.validate_session_token(token)) {
      mismatch = true;
      return "";
    }
    video_encoder_.set_quality_preset(preset);
    const QualityPresetSpec spec = get_quality_preset_spec(preset, preset == "1080p60");
    std::ostringstream oss;
    oss << "{\"ok\":true,\"preset\":\"" << json_escape(preset)
        << "\",\"width\":" << spec.width
        << ",\"height\":" << spec.height
        << ",\"fps\":" << spec.fps
        << ",\"bitrateKbps\":" << (spec.bitrate_bps / 1000) << "}";
    return oss.str();
  };

  if (!http_server_.start(config_.http_port, config_.static_dir, std::move(http_cbs))) {
    audio_encoder_.stop();
    video_encoder_.stop();
    return false;
  }

  {
    std::lock_guard<std::mutex> lock(signaling_mutex_);
    pending_offers_.clear();
    signaling_stop_ = false;
  }
  signaling_thread_ = std::thread(&PlayhouseStreamServer::signaling_worker_loop, this);

  discovery_.start(config_.discovery_port, [this]() { return build_beacon_info(); });
  running_ = true;
  return true;
}

void PlayhouseStreamServer::stop() {
  discovery_.stop();
  http_server_.stop();
  stop_signaling_worker();
  webrtc_.close_active_session();
  audio_encoder_.stop();
  video_encoder_.stop();
  {
    std::lock_guard<std::mutex> lock(events_mutex_);
    pending_events_.clear();
  }
  running_ = false;
}

bool PlayhouseStreamServer::is_running() const {
  return running_;
}

void PlayhouseStreamServer::push_rgba_frame(const PackedByteArray& rgba, int width, int height,
                                            int64_t pts_us) {
  if (!running_ || rgba.is_empty() || width <= 0 || height <= 0) return;
  video_encoder_.push_rgba(rgba.ptr(), static_cast<size_t>(rgba.size()), width, height, pts_us,
                           false);
}

void PlayhouseStreamServer::push_bgra_frame(const PackedByteArray& bgra, int width, int height,
                                            int64_t pts_us) {
  if (!running_ || bgra.is_empty() || width <= 0 || height <= 0) return;
  video_encoder_.push_rgba(bgra.ptr(), static_cast<size_t>(bgra.size()), width, height, pts_us,
                           true);
}

void PlayhouseStreamServer::push_audio_pcm(const PackedFloat32Array& stereo_f32, int sample_rate) {
  if (!running_ || stereo_f32.is_empty()) return;
  audio_encoder_.push_stereo_f32(stereo_f32.ptr(), static_cast<size_t>(stereo_f32.size()),
                                 sample_rate);
}

void PlayhouseStreamServer::set_quality_preset(const String& preset) {
  const std::string p = normalize_quality_preset(preset.utf8().get_data());
  if (p.empty()) return;
  config_.preset = p;
  video_encoder_.set_quality_preset(p);
}

void PlayhouseStreamServer::submit_offer_async(const String& offer_id, const Dictionary& offer) {
  if (!running_) return;
  PendingOffer pending;
  pending.offer_id = offer_id.utf8().get_data();
  pending.req.viewer_id =
      offer.has("viewerId") ? String(offer["viewerId"]).utf8().get_data() : "rx-web";
  pending.req.viewer_name =
      offer.has("viewerName") ? String(offer["viewerName"]).utf8().get_data() : "Web Receiver";
  pending.req.sdp = offer.has("sdp") ? String(offer["sdp"]).utf8().get_data() : "";
  pending.req.type = offer.has("type") ? String(offer["type"]).utf8().get_data() : "offer";
  if (offer.has("preset")) {
    pending.req.preset = normalize_quality_preset(String(offer["preset"]).utf8().get_data());
  }
  pending.req.replace = offer.has("replace") ? bool(offer["replace"]) : true;

  {
    std::lock_guard<std::mutex> lock(signaling_mutex_);
    if (signaling_stop_) return;
    pending_offers_.push_back(std::move(pending));
  }
  signaling_cv_.notify_one();
}

Dictionary PlayhouseStreamServer::add_remote_ice(const String& session_token,
                                                 const String& candidate,
                                                 const String& sdp_mid, int sdp_mline_index) {
  bool mismatch = false;
  const bool ok = webrtc_.add_remote_ice(
      session_token.utf8().get_data(),
      candidate.utf8().get_data(),
      sdp_mid.utf8().get_data(),
      sdp_mline_index,
      mismatch);
  Dictionary out;
  out["ok"] = ok;
  out["mismatch"] = mismatch;
  return out;
}

void PlayhouseStreamServer::signaling_worker_loop() {
  while (true) {
    PendingOffer job;
    {
      std::unique_lock<std::mutex> lock(signaling_mutex_);
      signaling_cv_.wait(lock, [this]() { return signaling_stop_ || !pending_offers_.empty(); });
      if (signaling_stop_) break;
      job = std::move(pending_offers_.front());
      pending_offers_.pop_front();
    }

    if (!job.req.preset.empty()) {
      video_encoder_.set_quality_preset(job.req.preset);
    }
    OfferResult res = webrtc_.handle_offer(job.req);
    if (res.ok) {
      video_encoder_.request_keyframe();
    }

    PendingEvent ev;
    ev.kind = PendingEvent::Kind::OfferAnswered;
    ev.offer_id = std::move(job.offer_id);
    ev.preset = job.req.preset.empty() ? video_encoder_.active_preset() : job.req.preset;
    ev.offer_result = std::move(res);
    enqueue_event(std::move(ev));
  }
}

void PlayhouseStreamServer::stop_signaling_worker() {
  {
    std::lock_guard<std::mutex> lock(signaling_mutex_);
    signaling_stop_ = true;
    pending_offers_.clear();
  }
  signaling_cv_.notify_all();
  if (signaling_thread_.joinable()) {
    signaling_thread_.join();
  }
}

Dictionary PlayhouseStreamServer::get_stats() const {
  const SessionStats rs = webrtc_.get_stats();
  Dictionary out;
  out["connected"] = rs.connected;
  out["busy"] = webrtc_.is_busy();
  out["hostId"] = String::utf8(config_.host_id.c_str());
  out["name"] = String::utf8(config_.name.c_str());
  out["viewerIp"] = String::utf8(rs.viewer_ip.c_str());
  out["encoderName"] = String::utf8(video_encoder_.encoder_name().c_str());
  out["width"] = video_encoder_.active_width();
  out["height"] = video_encoder_.active_height();
  out["fps"] = video_encoder_.active_fps();
  out["bitrateKbps"] = rs.bitrate_kbps > 0 ? rs.bitrate_kbps : video_encoder_.active_bitrate_kbps();
  out["rttMs"] = rs.rtt_ms;
  out["droppedFrames"] = static_cast<int64_t>(video_encoder_.dropped_frames());
  return out;
}

void PlayhouseStreamServer::enqueue_event(PendingEvent ev) {
  std::lock_guard<std::mutex> lock(events_mutex_);
  if (pending_events_.size() > 64) {
    // Drop oldest drive inputs if the main thread is momentarily behind.
    if (ev.kind == PendingEvent::Kind::Drive) return;
  }
  pending_events_.push_back(std::move(ev));
}

BeaconInfo PlayhouseStreamServer::build_beacon_info() const {
  const auto ips = detect_lan_ipv4_addresses();
  const int w = video_encoder_.active_width();
  const int h = video_encoder_.active_height();
  BeaconInfo info;
  info.ver = kStreamProtocolVersion;
  info.host_id = config_.host_id;
  info.name = config_.name;
  info.ip = ips.empty() ? "127.0.0.1" : ips.front();
  info.http_port = http_server_.bound_port() > 0 ? http_server_.bound_port() : config_.http_port;
  info.ws_port = config_.ws_port;
  info.res = std::to_string(w) + "x" + std::to_string(h);
  info.fps = video_encoder_.active_fps();
  info.busy = webrtc_.is_busy();
  info.encoder = video_encoder_.encoder_name();
  info.preset = video_encoder_.active_preset();
  return info;
}

std::string PlayhouseStreamServer::build_info_json() const {
  const auto ips = detect_lan_ipv4_addresses();
  const int w = video_encoder_.active_width();
  const int h = video_encoder_.active_height();
  const uint16_t port =
      http_server_.bound_port() > 0 ? http_server_.bound_port() : config_.http_port;

  std::ostringstream oss;
  oss << "{\"ver\":" << kStreamProtocolVersion
      << ",\"hostId\":\"" << json_escape(config_.host_id) << "\""
      << ",\"name\":\"" << json_escape(config_.name) << "\""
      << ",\"lanIps\":[";
  for (size_t i = 0; i < ips.size(); ++i) {
    if (i > 0) oss << ",";
    oss << "\"" << json_escape(ips[i]) << "\"";
  }
  oss << "],\"httpPort\":" << port
      << ",\"wsPort\":" << config_.ws_port
      << ",\"busy\":" << (webrtc_.is_busy() ? "true" : "false")
      << ",\"encoder\":\"" << json_escape(video_encoder_.encoder_name()) << "\""
      << ",\"preset\":\"" << json_escape(video_encoder_.active_preset()) << "\""
      << ",\"res\":\"" << w << "x" << h << "\""
      << ",\"width\":" << w
      << ",\"height\":" << h
      << ",\"fps\":" << video_encoder_.active_fps()
      << ",\"audioCodec\":\"opus\""
      << ",\"videoCodec\":\"h264\""
      << ",\"presets\":[\"1080p60\",\"720p60\",\"auto\"]}";
  return oss.str();
}

} // namespace godot
