#pragma once

#include <array>
#include <cstdint>
#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace playhouse::stream {

constexpr int kStreamProtocolVersion = 1;
constexpr uint16_t kDefaultHttpPort = 9480;
constexpr uint16_t kDefaultDiscoveryUdpPort = 9481;
constexpr uint16_t kDefaultWsBridgePort = 9482;
constexpr const char* kMdnsServiceType = "_playhouse._tcp";
constexpr int kAudioSampleRate = 48000;
constexpr int kAudioChannels = 2;
constexpr int kAudioFrameSamples = 960; // 20 ms @ 48 kHz
constexpr int kAudioBitrateBps = 128000;

struct QualityPresetSpec {
  std::string id;
  int width;
  int height;
  int fps;
  int bitrate_bps;
};

struct FrameSlot {
  std::vector<uint8_t> rgba;
  int width = 0;
  int height = 0;
  int64_t pts_us = 0;
  bool force_idr = false;
  bool is_bgra = false;
  uint64_t seq = 0;
};

// Bounded 2-slot ring buffer: producer never blocks; drops oldest frame if encoder lags.
class BoundedFrameRing {
 public:
  BoundedFrameRing() = default;

  // Returns true if an older unread frame was dropped to make room.
  bool push(const uint8_t* rgba, size_t byte_count, int width, int height, int64_t pts_us,
            bool force_idr = false, bool is_bgra = false);

  // Pops oldest available frame (or latest if prefer_latest=true).
  std::optional<FrameSlot> pop(bool prefer_latest = true);

  void request_next_idr();
  void clear();

  uint64_t dropped_frames() const;
  size_t pending_count() const;

 private:
  mutable std::mutex mutex_;
  std::array<FrameSlot, 2> slots_{};
  size_t read_idx_ = 0;
  size_t write_idx_ = 0;
  size_t count_ = 0;
  uint64_t next_seq_ = 1;
  uint64_t dropped_ = 0;
  bool pending_idr_ = false;
};

struct AnnexBNalu {
  size_t offset = 0; // Start of NALU payload (after start code)
  size_t size = 0;   // Payload length in bytes
  uint8_t nal_type = 0;
};

struct ControlMessage {
  std::string action; // "pause", "next", "shuffle", "preset"
  std::string preset; // populated when action == "preset"
};

struct DriveMessage {
  float steer = 0.0f;    // [-1, 1]
  float throttle = 0.0f; // [0, 1]
  bool brake = false;
  float air_pitch = 0.0f; // [-1, 1]
};

struct BeaconInfo {
  int ver = kStreamProtocolVersion;
  std::string host_id;
  std::string name;
  std::string ip;
  uint16_t http_port = kDefaultHttpPort;
  uint16_t ws_port = kDefaultWsBridgePort;
  std::string res = "1920x1080";
  int fps = 60;
  bool busy = false;
  std::string encoder;
  std::string preset = "1080p60";
};

struct HttpRequest {
  std::string method;
  std::string path;
  std::string query;
  std::map<std::string, std::string> headers; // lowercased keys
  std::string body;
};

struct HttpResponse {
  int status = 200;
  std::string reason = "OK";
  std::string content_type = "application/json";
  std::string body;
  std::map<std::string, std::string> headers;
  bool head_only = false;
};

struct HostConfig {
  std::string host_id = "ph-linux-host";
  std::string name = "Playhouse PC Host";
  uint16_t http_port = kDefaultHttpPort;
  uint16_t discovery_port = kDefaultDiscoveryUdpPort;
  uint16_t ws_port = kDefaultWsBridgePort;
  std::string preset = "1080p60";
  std::string static_dir; // optional path to dist/
  bool allow_replace = true;
};

std::string normalize_quality_preset(std::string_view raw);
QualityPresetSpec get_quality_preset_spec(std::string_view preset, bool auto_high = false);

// Scans an H.264 Annex-B byte buffer and returns all NALUs (excluding start codes).
std::vector<AnnexBNalu> parse_annex_b_nalus(const uint8_t* data, size_t size);
bool has_h264_idr_nalu(const std::vector<AnnexBNalu>& nalus);
bool has_h264_sps_pps(const std::vector<AnnexBNalu>& nalus);

// Minimal, strict JSON helpers (avoids pulling in heavy third-party JSON dependencies).
std::string json_escape(std::string_view raw);
std::optional<std::string> json_get_string(std::string_view json, std::string_view key);
std::optional<double> json_get_number(std::string_view json, std::string_view key);
std::optional<bool> json_get_bool(std::string_view json, std::string_view key);
std::string extract_json_string_field_raw(std::string_view json, std::string_view key);

std::optional<ControlMessage> parse_control_message_json(std::string_view json);
std::optional<DriveMessage> parse_drive_message_json(std::string_view json);

std::string serialize_beacon_json(const BeaconInfo& info);
std::optional<BeaconInfo> parse_beacon_json(std::string_view json, std::string_view fallback_ip = "");

// HTTP/1.1 framing helpers for embedded signaling server.
std::optional<HttpRequest> parse_http_request(std::string_view raw);
std::string serialize_http_response(const HttpResponse& resp);
std::string get_query_param(std::string_view query, std::string_view key);
std::string guess_mime_type(std::string_view path);

// Returns non-loopback IPv4 addresses on local interfaces (POSIX).
std::vector<std::string> detect_lan_ipv4_addresses();
std::string generate_session_token(uint64_t nonce);

// Builds a minimal DNS-SD mDNS PTR+SRV+TXT+A response packet for _playhouse._tcp.local.
std::vector<uint8_t> build_mdns_announce_packet(const BeaconInfo& info, uint32_t ttl_sec = 60);

// Checks whether a raw mDNS UDP query packet asks for _playhouse._tcp.local. or _services._dns-sd._udp.local.
bool is_mdns_playhouse_query(const uint8_t* data, size_t size);

} // namespace playhouse::stream
