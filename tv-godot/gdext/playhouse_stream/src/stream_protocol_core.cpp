#include "stream_protocol_core.hpp"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstring>
#include <iomanip>
#include <random>
#include <sstream>

#if defined(__linux__) || defined(__APPLE__)
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <netinet/in.h>
#endif

namespace playhouse::stream {

namespace {

std::string to_lower(std::string_view s) {
  std::string out;
  out.reserve(s.size());
  for (unsigned char c : s) {
    out.push_back(static_cast<char>(std::tolower(c)));
  }
  return out;
}

std::string trim(std::string_view s) {
  size_t begin = 0;
  while (begin < s.size() && std::isspace(static_cast<unsigned char>(s[begin]))) ++begin;
  size_t end = s.size();
  while (end > begin && std::isspace(static_cast<unsigned char>(s[end - 1]))) --end;
  return std::string(s.substr(begin, end - begin));
}

bool find_json_value_start(std::string_view json, std::string_view key, size_t& out_pos) {
  const std::string needle = "\"" + std::string(key) + "\"";
  bool in_string = false;
  bool escaped = false;
  for (size_t i = 0; i < json.size(); ++i) {
    const char c = json[i];
    if (in_string) {
      if (escaped) {
        escaped = false;
      } else if (c == '\\') {
        escaped = true;
      } else if (c == '"') {
        in_string = false;
      }
      continue;
    }
    if (c == '"') {
      if (json.substr(i, needle.size()) == needle) {
        size_t pos = i + needle.size();
        while (pos < json.size() && std::isspace(static_cast<unsigned char>(json[pos]))) ++pos;
        if (pos < json.size() && json[pos] == ':') {
          ++pos;
          while (pos < json.size() && std::isspace(static_cast<unsigned char>(json[pos]))) ++pos;
          out_pos = pos;
          return true;
        }
      }
      in_string = true;
    }
  }
  return false;
}

bool parse_json_string_at(std::string_view json, size_t pos, std::string& out) {
  if (pos >= json.size() || json[pos] != '"') return false;
  ++pos;
  out.clear();
  while (pos < json.size()) {
    const char c = json[pos++];
    if (c == '"') return true;
    if (c == '\\') {
      if (pos >= json.size()) return false;
      const char e = json[pos++];
      switch (e) {
        case '"': out.push_back('"'); break;
        case '\\': out.push_back('\\'); break;
        case '/': out.push_back('/'); break;
        case 'b': out.push_back('\b'); break;
        case 'f': out.push_back('\f'); break;
        case 'n': out.push_back('\n'); break;
        case 'r': out.push_back('\r'); break;
        case 't': out.push_back('\t'); break;
        case 'u': {
          if (pos + 4 > json.size()) return false;
          unsigned code = 0;
          for (int k = 0; k < 4; ++k) {
            char h = json[pos++];
            code <<= 4;
            if (h >= '0' && h <= '9') code |= static_cast<unsigned>(h - '0');
            else if (h >= 'a' && h <= 'f') code |= static_cast<unsigned>(10 + h - 'a');
            else if (h >= 'A' && h <= 'F') code |= static_cast<unsigned>(10 + h - 'A');
            else return false;
          }
          if (code < 0x80) out.push_back(static_cast<char>(code));
          else out.push_back('?');
          break;
        }
        default:
          return false;
      }
    } else {
      out.push_back(c);
    }
  }
  return false;
}

void append_u16_be(std::vector<uint8_t>& buf, uint16_t v) {
  buf.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
  buf.push_back(static_cast<uint8_t>(v & 0xFF));
}

void append_u32_be(std::vector<uint8_t>& buf, uint32_t v) {
  buf.push_back(static_cast<uint8_t>((v >> 24) & 0xFF));
  buf.push_back(static_cast<uint8_t>((v >> 16) & 0xFF));
  buf.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
  buf.push_back(static_cast<uint8_t>(v & 0xFF));
}

void append_dns_name(std::vector<uint8_t>& buf, std::string_view name) {
  size_t pos = 0;
  while (pos < name.size()) {
    size_t dot = name.find('.', pos);
    if (dot == std::string_view::npos) dot = name.size();
    const size_t len = std::min<size_t>(63, dot - pos);
    if (len > 0) {
      buf.push_back(static_cast<uint8_t>(len));
      buf.insert(buf.end(), name.begin() + static_cast<ptrdiff_t>(pos),
                 name.begin() + static_cast<ptrdiff_t>(pos + len));
    }
    pos = dot + 1;
  }
  buf.push_back(0);
}

void append_txt_kv(std::vector<uint8_t>& buf, std::string_view key, std::string_view val) {
  std::string kv = std::string(key) + "=" + std::string(val);
  if (kv.size() > 255) kv.resize(255);
  buf.push_back(static_cast<uint8_t>(kv.size()));
  buf.insert(buf.end(), kv.begin(), kv.end());
}

std::string sanitize_dns_label(std::string_view raw) {
  std::string out;
  out.reserve(raw.size());
  for (unsigned char c : raw) {
    if (std::isalnum(c) || c == '-') out.push_back(static_cast<char>(c));
    else if (c == ' ' || c == '_') out.push_back('-');
  }
  if (out.empty()) out = "playhouse-host";
  if (out.size() > 48) out.resize(48);
  return out;
}

} // namespace

// ---------------------------------------------------------------------------
// BoundedFrameRing
// ---------------------------------------------------------------------------

bool BoundedFrameRing::push(const uint8_t* rgba, size_t byte_count, int width, int height,
                            int64_t pts_us, bool force_idr, bool is_bgra) {
  if (!rgba || byte_count == 0 || width <= 0 || height <= 0) return false;

  std::lock_guard<std::mutex> lock(mutex_);
  bool dropped = false;
  if (count_ == slots_.size()) {
    // Drop oldest frame so latency never accumulates.
    read_idx_ = (read_idx_ + 1) % slots_.size();
    --count_;
    ++dropped_;
    dropped = true;
  }

  FrameSlot& slot = slots_[write_idx_];
  slot.rgba.assign(rgba, rgba + byte_count);
  slot.width = width;
  slot.height = height;
  slot.pts_us = pts_us;
  slot.force_idr = force_idr || pending_idr_;
  slot.is_bgra = is_bgra;
  slot.seq = next_seq_++;
  pending_idr_ = false;

  write_idx_ = (write_idx_ + 1) % slots_.size();
  ++count_;
  return dropped;
}

std::optional<FrameSlot> BoundedFrameRing::pop(bool prefer_latest) {
  std::lock_guard<std::mutex> lock(mutex_);
  if (count_ == 0) return std::nullopt;

  bool preserve_idr = false;
  if (prefer_latest && count_ > 1) {
    preserve_idr = slots_[read_idx_].force_idr;
    read_idx_ = (read_idx_ + 1) % slots_.size();
    --count_;
    ++dropped_;
  }

  FrameSlot out = std::move(slots_[read_idx_]);
  if (preserve_idr) out.force_idr = true;
  slots_[read_idx_].rgba.clear();
  read_idx_ = (read_idx_ + 1) % slots_.size();
  --count_;
  return out;
}

void BoundedFrameRing::request_next_idr() {
  std::lock_guard<std::mutex> lock(mutex_);
  pending_idr_ = true;
}

void BoundedFrameRing::clear() {
  std::lock_guard<std::mutex> lock(mutex_);
  for (auto& s : slots_) {
    s.rgba.clear();
    s.width = 0;
    s.height = 0;
    s.pts_us = 0;
    s.force_idr = false;
  }
  read_idx_ = 0;
  write_idx_ = 0;
  count_ = 0;
}

uint64_t BoundedFrameRing::dropped_frames() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return dropped_;
}

size_t BoundedFrameRing::pending_count() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return count_;
}

// ---------------------------------------------------------------------------
// Quality Presets
// ---------------------------------------------------------------------------

std::string normalize_quality_preset(std::string_view raw) {
  const std::string clean = to_lower(trim(raw));
  if (clean == "1080p60") return "1080p60";
  if (clean == "720p60") return "720p60";
  if (clean == "auto") return "auto";
  return "";
}

QualityPresetSpec get_quality_preset_spec(std::string_view preset, bool auto_high) {
  const std::string norm = normalize_quality_preset(preset);
  if (norm == "1080p60" || (norm == "auto" && auto_high)) {
    return QualityPresetSpec{norm.empty() ? "1080p60" : norm, 1920, 1080, 60, 12'000'000};
  }
  return QualityPresetSpec{norm.empty() ? "720p60" : norm, 1280, 720, 60, 6'000'000};
}

// ---------------------------------------------------------------------------
// Annex-B NALU Parser
// ---------------------------------------------------------------------------

std::vector<AnnexBNalu> parse_annex_b_nalus(const uint8_t* data, size_t size) {
  std::vector<AnnexBNalu> nalus;
  if (!data || size < 4) return nalus;

  auto find_start = [&](size_t from, size_t& prefix_len) -> size_t {
    for (size_t i = from; i + 3 <= size; ++i) {
      if (data[i] == 0 && data[i + 1] == 0) {
        if (i + 3 < size && data[i + 2] == 0 && data[i + 3] == 1) {
          prefix_len = 4;
          return i;
        }
        if (data[i + 2] == 1) {
          prefix_len = 3;
          return i;
        }
      }
    }
    return size;
  };

  size_t prefix_len = 0;
  size_t pos = find_start(0, prefix_len);
  while (pos < size) {
    const size_t nalu_start = pos + prefix_len;
    size_t next_prefix = 0;
    const size_t next_pos = find_start(nalu_start, next_prefix);
    if (nalu_start < next_pos) {
      AnnexBNalu n;
      n.offset = nalu_start;
      n.size = next_pos - nalu_start;
      n.nal_type = data[nalu_start] & 0x1F;
      nalus.push_back(n);
    }
    pos = next_pos;
    prefix_len = next_prefix;
  }
  return nalus;
}

bool has_h264_idr_nalu(const std::vector<AnnexBNalu>& nalus) {
  for (const auto& n : nalus) {
    if (n.nal_type == 5) return true;
  }
  return false;
}

bool has_h264_sps_pps(const std::vector<AnnexBNalu>& nalus) {
  bool sps = false;
  bool pps = false;
  for (const auto& n : nalus) {
    if (n.nal_type == 7) sps = true;
    if (n.nal_type == 8) pps = true;
  }
  return sps && pps;
}

// ---------------------------------------------------------------------------
// Minimal JSON Helpers
// ---------------------------------------------------------------------------

std::string json_escape(std::string_view raw) {
  std::string out;
  out.reserve(raw.size() + 8);
  for (unsigned char c : raw) {
    switch (c) {
      case '"': out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\b': out += "\\b"; break;
      case '\f': out += "\\f"; break;
      case '\n': out += "\\n"; break;
      case '\r': out += "\\r"; break;
      case '\t': out += "\\t"; break;
      default:
        if (c < 0x20) {
          std::ostringstream oss;
          oss << "\\u" << std::hex << std::setw(4) << std::setfill('0') << static_cast<int>(c);
          out += oss.str();
        } else {
          out.push_back(static_cast<char>(c));
        }
        break;
    }
  }
  return out;
}

std::optional<std::string> json_get_string(std::string_view json, std::string_view key) {
  size_t pos = 0;
  if (!find_json_value_start(json, key, pos)) return std::nullopt;
  std::string val;
  if (!parse_json_string_at(json, pos, val)) return std::nullopt;
  return val;
}

std::optional<double> json_get_number(std::string_view json, std::string_view key) {
  size_t pos = 0;
  if (!find_json_value_start(json, key, pos) || pos >= json.size()) return std::nullopt;
  if (!(json[pos] == '-' || std::isdigit(static_cast<unsigned char>(json[pos])))) {
    return std::nullopt;
  }
  std::string slice(json.substr(pos, std::min<size_t>(48, json.size() - pos)));
  char* end_ptr = nullptr;
  const double v = std::strtod(slice.c_str(), &end_ptr);
  if (end_ptr == slice.c_str() || !std::isfinite(v)) return std::nullopt;
  return v;
}

std::optional<bool> json_get_bool(std::string_view json, std::string_view key) {
  size_t pos = 0;
  if (!find_json_value_start(json, key, pos)) return std::nullopt;
  if (json.substr(pos, 4) == "true") return true;
  if (json.substr(pos, 5) == "false") return false;
  return std::nullopt;
}

std::string extract_json_string_field_raw(std::string_view json, std::string_view key) {
  return json_get_string(json, key).value_or("");
}

// ---------------------------------------------------------------------------
// DataChannel & Discovery Messages
// ---------------------------------------------------------------------------

std::optional<ControlMessage> parse_control_message_json(std::string_view json) {
  const auto action = json_get_string(json, "action");
  if (!action.has_value()) return std::nullopt;
  if (*action == "pause" || *action == "next" || *action == "shuffle") {
    return ControlMessage{*action, ""};
  }
  if (*action == "preset") {
    const auto raw_preset = json_get_string(json, "preset");
    if (!raw_preset.has_value()) return std::nullopt;
    const std::string norm = normalize_quality_preset(*raw_preset);
    if (norm.empty()) return std::nullopt;
    return ControlMessage{"preset", norm};
  }
  return std::nullopt;
}

std::optional<DriveMessage> parse_drive_message_json(std::string_view json) {
  const auto steer = json_get_number(json, "steer");
  if (!steer.has_value()) return std::nullopt;

  DriveMessage msg;
  msg.steer = static_cast<float>(std::clamp(*steer, -1.0, 1.0));

  if (const auto throttle = json_get_number(json, "throttle"); throttle.has_value()) {
    msg.throttle = static_cast<float>(std::clamp(*throttle, 0.0, 1.0));
  }
  if (const auto brake_b = json_get_bool(json, "brake"); brake_b.has_value()) {
    msg.brake = *brake_b;
  } else if (const auto brake_n = json_get_number(json, "brake"); brake_n.has_value()) {
    msg.brake = (*brake_n >= 0.5);
  }
  if (const auto pitch = json_get_number(json, "airPitch"); pitch.has_value()) {
    msg.air_pitch = static_cast<float>(std::clamp(*pitch, -1.0, 1.0));
  }
  return msg;
}

std::string serialize_beacon_json(const BeaconInfo& info) {
  std::ostringstream oss;
  oss << "{\"type\":\"playhouse-host\""
      << ",\"ver\":" << info.ver
      << ",\"hostId\":\"" << json_escape(info.host_id) << "\""
      << ",\"name\":\"" << json_escape(info.name) << "\""
      << ",\"ip\":\"" << json_escape(info.ip) << "\""
      << ",\"httpPort\":" << info.http_port
      << ",\"wsPort\":" << info.ws_port
      << ",\"res\":\"" << json_escape(info.res) << "\""
      << ",\"fps\":" << info.fps
      << ",\"busy\":" << (info.busy ? "true" : "false");
  if (!info.encoder.empty()) {
    oss << ",\"encoder\":\"" << json_escape(info.encoder) << "\"";
  }
  if (!info.preset.empty()) {
    oss << ",\"preset\":\"" << json_escape(info.preset) << "\"";
  }
  oss << "}";
  return oss.str();
}

std::optional<BeaconInfo> parse_beacon_json(std::string_view json, std::string_view fallback_ip) {
  const auto type = json_get_string(json, "type");
  if (type.has_value() && !type->empty() && *type != "playhouse-host") {
    return std::nullopt;
  }
  const auto ver = json_get_number(json, "ver");
  const auto host_id = json_get_string(json, "hostId");
  const auto name = json_get_string(json, "name");
  if (!ver.has_value() || *ver < 1.0 || !host_id.has_value() || host_id->empty() ||
      !name.has_value() || name->empty()) {
    return std::nullopt;
  }

  BeaconInfo out;
  out.ver = static_cast<int>(*ver);
  out.host_id = *host_id;
  out.name = name->substr(0, 64);
  out.ip = json_get_string(json, "ip").value_or("");
  if (out.ip.empty()) out.ip = std::string(fallback_ip);
  if (out.ip.empty()) return std::nullopt;

  if (const auto hp = json_get_number(json, "httpPort"); hp.has_value()) {
    if (*hp < 1.0 || *hp > 65535.0) return std::nullopt;
    out.http_port = static_cast<uint16_t>(*hp);
  }
  if (const auto wp = json_get_number(json, "wsPort"); wp.has_value()) {
    if (*wp < 0.0 || *wp > 65535.0) return std::nullopt;
    out.ws_port = static_cast<uint16_t>(*wp);
  }
  out.res = json_get_string(json, "res").value_or("1920x1080");
  if (const auto fps = json_get_number(json, "fps"); fps.has_value()) {
    out.fps = static_cast<int>(std::clamp(*fps, 1.0, 120.0));
  }
  out.busy = json_get_bool(json, "busy").value_or(false);
  out.encoder = json_get_string(json, "encoder").value_or("");
  const std::string preset = normalize_quality_preset(json_get_string(json, "preset").value_or(""));
  if (!preset.empty()) out.preset = preset;
  return out;
}

// ---------------------------------------------------------------------------
// HTTP Helpers
// ---------------------------------------------------------------------------

std::optional<HttpRequest> parse_http_request(std::string_view raw) {
  const size_t header_end = raw.find("\r\n\r\n");
  if (header_end == std::string_view::npos) return std::nullopt;

  HttpRequest req;
  const std::string_view head = raw.substr(0, header_end);
  req.body = std::string(raw.substr(header_end + 4));

  size_t line_end = head.find("\r\n");
  const std::string_view req_line =
      line_end == std::string_view::npos ? head : head.substr(0, line_end);
  const size_t sp1 = req_line.find(' ');
  const size_t sp2 = sp1 == std::string_view::npos ? std::string_view::npos : req_line.find(' ', sp1 + 1);
  if (sp1 == std::string_view::npos || sp2 == std::string_view::npos) return std::nullopt;

  req.method = std::string(req_line.substr(0, sp1));
  const std::string_view target = req_line.substr(sp1 + 1, sp2 - sp1 - 1);
  const size_t qpos = target.find('?');
  if (qpos == std::string_view::npos) {
    req.path = std::string(target);
  } else {
    req.path = std::string(target.substr(0, qpos));
    req.query = std::string(target.substr(qpos + 1));
  }

  size_t pos = line_end == std::string_view::npos ? head.size() : line_end + 2;
  while (pos < head.size()) {
    size_t next = head.find("\r\n", pos);
    const std::string_view line =
        next == std::string_view::npos ? head.substr(pos) : head.substr(pos, next - pos);
    const size_t colon = line.find(':');
    if (colon != std::string_view::npos) {
      req.headers[to_lower(trim(line.substr(0, colon)))] = trim(line.substr(colon + 1));
    }
    if (next == std::string_view::npos) break;
    pos = next + 2;
  }
  return req;
}

std::string serialize_http_response(const HttpResponse& resp) {
  std::ostringstream oss;
  oss << "HTTP/1.1 " << resp.status << " " << resp.reason << "\r\n"
      << "Content-Type: " << resp.content_type << "\r\n"
      << "Content-Length: " << resp.body.size() << "\r\n"
      << "Access-Control-Allow-Origin: *\r\n"
      << "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
      << "Access-Control-Allow-Headers: Content-Type, X-Session-Token\r\n"
      << "Cache-Control: no-store\r\n"
      << "Connection: close\r\n";
  for (const auto& [k, v] : resp.headers) {
    oss << k << ": " << v << "\r\n";
  }
  oss << "\r\n";
  if (!resp.head_only) {
    oss << resp.body;
  }
  return oss.str();
}

std::string get_query_param(std::string_view query, std::string_view key) {
  size_t pos = 0;
  while (pos < query.size()) {
    size_t amp = query.find('&', pos);
    if (amp == std::string_view::npos) amp = query.size();
    const std::string_view pair = query.substr(pos, amp - pos);
    const size_t eq = pair.find('=');
    if (eq != std::string_view::npos && pair.substr(0, eq) == key) {
      return std::string(pair.substr(eq + 1));
    }
    pos = amp + 1;
  }
  return "";
}

std::string guess_mime_type(std::string_view path) {
  const std::string lower = to_lower(path);
  if (lower.ends_with(".html")) return "text/html; charset=utf-8";
  if (lower.ends_with(".js") || lower.ends_with(".mjs")) return "application/javascript; charset=utf-8";
  if (lower.ends_with(".css")) return "text/css; charset=utf-8";
  if (lower.ends_with(".json")) return "application/json";
  if (lower.ends_with(".svg")) return "image/svg+xml";
  if (lower.ends_with(".png")) return "image/png";
  if (lower.ends_with(".wasm")) return "application/wasm";
  if (lower.ends_with(".webmanifest")) return "application/manifest+json";
  return "application/octet-stream";
}

// ---------------------------------------------------------------------------
// LAN IPv4 Detection & Tokens
// ---------------------------------------------------------------------------

std::vector<std::string> detect_lan_ipv4_addresses() {
  std::vector<std::string> ips;
#if defined(__linux__) || defined(__APPLE__)
  struct ifaddrs* ifaddr = nullptr;
  if (getifaddrs(&ifaddr) != 0) return ips;
  for (auto* ifa = ifaddr; ifa != nullptr; ifa = ifa->ifa_next) {
    if (!ifa->ifa_addr || ifa->ifa_addr->sa_family != AF_INET) continue;
    auto* sin = reinterpret_cast<struct sockaddr_in*>(ifa->ifa_addr);
    char buf[INET_ADDRSTRLEN] = {};
    if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;
    const std::string ip(buf);
    if (ip.rfind("127.", 0) == 0 || ip.rfind("169.254.", 0) == 0) continue;
    if (std::find(ips.begin(), ips.end(), ip) == ips.end()) {
      ips.push_back(ip);
    }
  }
  freeifaddrs(ifaddr);
#endif
  return ips;
}

std::string generate_session_token(uint64_t nonce) {
  std::random_device rd;
  const uint64_t now = static_cast<uint64_t>(
      std::chrono::steady_clock::now().time_since_epoch().count());
  std::ostringstream oss;
  oss << "tok-" << std::hex << (now ^ (nonce * 0x9e3779b97f4a7c15ULL)) << "-" << rd();
  return oss.str();
}

// ---------------------------------------------------------------------------
// Minimal mDNS Responder Packet Builder (_playhouse._tcp.local.)
// ---------------------------------------------------------------------------

std::vector<uint8_t> build_mdns_announce_packet(const BeaconInfo& info, uint32_t ttl_sec) {
  std::vector<uint8_t> pkt;
  pkt.reserve(384);

  // DNS Header: ID=0, Flags=0x8400 (QR=1, AA=1), QD=0, AN=4, NS=0, AR=0
  append_u16_be(pkt, 0x0000);
  append_u16_be(pkt, 0x8400);
  append_u16_be(pkt, 0);
  append_u16_be(pkt, 4);
  append_u16_be(pkt, 0);
  append_u16_be(pkt, 0);

  const std::string service_fqdn = std::string(kMdnsServiceType) + ".local";
  const std::string label = sanitize_dns_label(info.name + "-" + info.host_id);
  const std::string instance_fqdn = label + "." + service_fqdn;
  const std::string host_fqdn = label + ".local";

  // 1) PTR record: _playhouse._tcp.local -> <instance>._playhouse._tcp.local
  append_dns_name(pkt, service_fqdn);
  append_u16_be(pkt, 12);     // TYPE PTR
  append_u16_be(pkt, 0x0001); // CLASS IN
  append_u32_be(pkt, ttl_sec);
  std::vector<uint8_t> ptr_data;
  append_dns_name(ptr_data, instance_fqdn);
  append_u16_be(pkt, static_cast<uint16_t>(ptr_data.size()));
  pkt.insert(pkt.end(), ptr_data.begin(), ptr_data.end());

  // 2) SRV record: <instance> -> <host>.local:<httpPort>
  append_dns_name(pkt, instance_fqdn);
  append_u16_be(pkt, 33);     // TYPE SRV
  append_u16_be(pkt, 0x8001); // CLASS IN + cache-flush
  append_u32_be(pkt, ttl_sec);
  std::vector<uint8_t> srv_data;
  append_u16_be(srv_data, 0);
  append_u16_be(srv_data, 0);
  append_u16_be(srv_data, info.http_port);
  append_dns_name(srv_data, host_fqdn);
  append_u16_be(pkt, static_cast<uint16_t>(srv_data.size()));
  pkt.insert(pkt.end(), srv_data.begin(), srv_data.end());

  // 3) TXT record matching contracts/stream-protocol.md §2.1
  append_dns_name(pkt, instance_fqdn);
  append_u16_be(pkt, 16);     // TYPE TXT
  append_u16_be(pkt, 0x8001); // CLASS IN + cache-flush
  append_u32_be(pkt, ttl_sec);
  std::vector<uint8_t> txt_data;
  append_txt_kv(txt_data, "name", info.name);
  append_txt_kv(txt_data, "ver", std::to_string(info.ver));
  append_txt_kv(txt_data, "hostId", info.host_id);
  append_txt_kv(txt_data, "httpPort", std::to_string(info.http_port));
  append_txt_kv(txt_data, "wsPort", std::to_string(info.ws_port));
  append_txt_kv(txt_data, "res", info.res);
  append_txt_kv(txt_data, "fps", std::to_string(info.fps));
  append_txt_kv(txt_data, "busy", info.busy ? "1" : "0");
  append_u16_be(pkt, static_cast<uint16_t>(txt_data.size()));
  pkt.insert(pkt.end(), txt_data.begin(), txt_data.end());

  // 4) A record: <host>.local -> IPv4
  append_dns_name(pkt, host_fqdn);
  append_u16_be(pkt, 1);      // TYPE A
  append_u16_be(pkt, 0x8001); // CLASS IN + cache-flush
  append_u32_be(pkt, ttl_sec);
  append_u16_be(pkt, 4);
  uint8_t addr[4] = {127, 0, 0, 1};
#if defined(__linux__) || defined(__APPLE__)
  struct in_addr in{};
  if (inet_pton(AF_INET, info.ip.c_str(), &in) == 1) {
    std::memcpy(addr, &in.s_addr, 4);
  }
#endif
  pkt.insert(pkt.end(), addr, addr + 4);

  return pkt;
}

bool is_mdns_playhouse_query(const uint8_t* data, size_t size) {
  if (!data || size < 12) return false;
  const uint16_t flags = static_cast<uint16_t>((data[2] << 8) | data[3]);
  if ((flags & 0x8000) != 0) return false; // Skip responses
  const std::string_view raw(reinterpret_cast<const char*>(data), size);
  return raw.find("_playhouse") != std::string_view::npos;
}

} // namespace playhouse::stream
