#include "stream_protocol_core.hpp"

#include <cassert>
#include <cmath>
#include <iostream>
#include <string>
#include <vector>

using namespace playhouse::stream;

int main() {
  // 1) Bounded 2-slot frame ring drops oldest when full & preserves IDR flag
  BoundedFrameRing ring;
  std::vector<uint8_t> f1(16, 1), f2(16, 2), f3(16, 3);
  assert(!ring.push(f1.data(), f1.size(), 2, 2, 100, true));
  assert(!ring.push(f2.data(), f2.size(), 2, 2, 200, false));
  assert(ring.push(f3.data(), f3.size(), 2, 2, 300, false)); // drops f1
  assert(ring.dropped_frames() == 1);
  assert(ring.pending_count() == 2);
  auto popped = ring.pop(true); // drops f2, returns f3
  assert(popped.has_value());
  assert(popped->rgba[0] == 3);
  assert(popped->pts_us == 300);
  assert(ring.dropped_frames() == 2);
  assert(!ring.pop(true).has_value());

  ring.request_next_idr();
  assert(!ring.push(f1.data(), f1.size(), 2, 2, 400, false));
  auto idr_frame = ring.pop(false);
  assert(idr_frame.has_value() && idr_frame->force_idr);

  // 2) Quality presets
  assert(normalize_quality_preset(" 1080P60 ") == "1080p60");
  assert(normalize_quality_preset("720p60") == "720p60");
  assert(normalize_quality_preset("auto") == "auto");
  assert(normalize_quality_preset("bogus").empty());
  const auto p1080 = get_quality_preset_spec("1080p60");
  assert(p1080.width == 1920 && p1080.height == 1080 && p1080.bitrate_bps == 12'000'000);
  const auto p720 = get_quality_preset_spec("720p60");
  assert(p720.width == 1280 && p720.height == 720 && p720.bitrate_bps == 6'000'000);

  // 3) Annex-B NALU parser (SPS=7, PPS=8, IDR=5)
  const std::vector<uint8_t> annex_b = {
      0x00, 0x00, 0x00, 0x01, 0x67, 0x42, 0x00, 0x1F, // SPS
      0x00, 0x00, 0x00, 0x01, 0x68, 0xCE, 0x38, 0x80, // PPS
      0x00, 0x00, 0x01, 0x65, 0x88, 0x84, 0x00, 0x33, // IDR (3-byte start code)
  };
  const auto nalus = parse_annex_b_nalus(annex_b.data(), annex_b.size());
  assert(nalus.size() == 3);
  assert(has_h264_sps_pps(nalus));
  assert(has_h264_idr_nalu(nalus));

  // 4) Control & drive DataChannel parsing + clamping
  auto ctrl_pause = parse_control_message_json(R"({"action":"pause"})");
  assert(ctrl_pause.has_value() && ctrl_pause->action == "pause");
  auto ctrl_preset = parse_control_message_json(R"({"action":"preset","preset":"720p60"})");
  assert(ctrl_preset.has_value() && ctrl_preset->action == "preset" && ctrl_preset->preset == "720p60");
  assert(!parse_control_message_json(R"({"action":"preset","preset":"4k"})").has_value());
  assert(!parse_control_message_json(R"({"action":"unknown"})").has_value());

  auto drive = parse_drive_message_json(R"({"steer":2.5,"throttle":1.5,"brake":true,"airPitch":-9.0})");
  assert(drive.has_value());
  assert(std::fabs(drive->steer - 1.0f) < 1e-4f);
  assert(std::fabs(drive->throttle - 1.0f) < 1e-4f);
  assert(drive->brake);
  assert(std::fabs(drive->air_pitch + 1.0f) < 1e-4f);
  assert(!parse_drive_message_json(R"({"steer":"left"})").has_value());

  // 5) UDP discovery beacon round-trip
  BeaconInfo orig;
  orig.ver = 1;
  orig.host_id = "ph-test-01";
  orig.name = "Living Room PC";
  orig.ip = "192.168.0.11";
  orig.http_port = 9480;
  orig.ws_port = 9482;
  orig.res = "1920x1080";
  orig.fps = 60;
  orig.busy = true;
  orig.encoder = "h264_nvenc";
  orig.preset = "1080p60";
  const std::string beacon_json = serialize_beacon_json(orig);
  const auto parsed_beacon = parse_beacon_json(beacon_json);
  assert(parsed_beacon.has_value());
  assert(parsed_beacon->host_id == orig.host_id);
  assert(parsed_beacon->name == orig.name);
  assert(parsed_beacon->ip == orig.ip);
  assert(parsed_beacon->http_port == 9480);
  assert(parsed_beacon->ws_port == 9482);
  assert(parsed_beacon->busy == true);
  assert(parsed_beacon->encoder == "h264_nvenc");
  assert(!parse_beacon_json(R"({"type":"wrong","ver":1,"hostId":"a","name":"b","ip":"1.2.3.4"})").has_value());

  // 6) HTTP request/response framing
  const std::string raw_req =
      "POST /api/stream/ice?sessionToken=tok-1 HTTP/1.1\r\n"
      "Host: 127.0.0.1:9480\r\n"
      "X-Session-Token: tok-1\r\n"
      "Content-Length: 11\r\n\r\n"
      "{\"ok\":true}";
  const auto req = parse_http_request(raw_req);
  assert(req.has_value());
  assert(req->method == "POST");
  assert(req->path == "/api/stream/ice");
  assert(get_query_param(req->query, "sessionToken") == "tok-1");
  assert(req->headers.at("x-session-token") == "tok-1");
  assert(req->body == "{\"ok\":true}");

  const std::string wire = serialize_http_response(HttpResponse{200, "OK", "application/json", "{\"ok\":true}", {}});
  assert(wire.find("Access-Control-Allow-Origin: *") != std::string::npos);
  assert(wire.find("HTTP/1.1 200 OK") == 0);

  // 7) mDNS packet builder & query detector
  const auto mdns_pkt = build_mdns_announce_packet(orig);
  assert(mdns_pkt.size() > 60);
  assert(mdns_pkt[2] == 0x84 && mdns_pkt[3] == 0x00); // QR=1, AA=1
  std::vector<uint8_t> query = {0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0};
  const std::string qname = "_playhouse._tcp.local";
  query.insert(query.end(), qname.begin(), qname.end());
  assert(is_mdns_playhouse_query(query.data(), query.size()));
  assert(!is_mdns_playhouse_query(mdns_pkt.data(), mdns_pkt.size()));

  std::cout << "PASS: test_stream_core (all assertions passed)" << std::endl;
  return 0;
}
