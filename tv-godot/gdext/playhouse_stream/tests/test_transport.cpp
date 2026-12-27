#include "http_signal_server.hpp"
#include "stream_protocol_core.hpp"
#include "webrtc_session.hpp"

#include <cassert>
#include <chrono>
#include <iostream>
#include <string>
#include <thread>

#include <rtc/rtc.hpp>

#if defined(__linux__) || defined(__APPLE__)
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>
#endif

using namespace playhouse::stream;

int main() {
  // 1) UDP discovery beacon parse/round-trip
  BeaconInfo info;
  info.host_id = "ph-loop";
  info.name = "Loopback Host";
  info.ip = "127.0.0.1";
  info.http_port = 9480;
  info.ws_port = 9482;
  const auto parsed = parse_beacon_json(serialize_beacon_json(info));
  assert(parsed.has_value() && parsed->host_id == "ph-loop");

  // 2) WebRTC SDP offer/answer loopback via HttpSignalServer::dispatch_request
  WebRtcSession host_rtc;
  HttpSignalServer http;
  SignalServerCallbacks cbs;
  cbs.get_info_json = []() { return "{\"ver\":1,\"hostId\":\"ph-loop\",\"busy\":false}"; };
  cbs.handle_offer = [&](const OfferRequest& req) { return host_rtc.handle_offer(req); };
  cbs.add_ice = [&](const std::string& tok, const std::string& c, const std::string& mid, int m,
                    bool& mismatch) {
    return host_rtc.add_remote_ice(tok, c, mid, m, mismatch);
  };
  cbs.get_answer = [&](const std::string& tok, std::string& sdp,
                       std::vector<std::string>& cands, bool& mismatch) {
    return host_rtc.get_answer_state(tok, sdp, cands, mismatch);
  };
  cbs.set_preset = [&](const std::string& tok, const std::string& preset, bool& mismatch) -> std::string {
    if (!host_rtc.validate_session_token(tok)) {
      mismatch = true;
      return "";
    }
    return "{\"ok\":true,\"preset\":\"" + preset + "\"}";
  };
  assert(http.start(0, "", std::move(cbs)));

  rtc::Configuration client_cfg;
  client_cfg.iceServers.clear();
  rtc::PeerConnection client_pc(client_cfg);
  std::string client_offer_sdp;
  client_pc.onLocalDescription([&](rtc::Description desc) { client_offer_sdp = std::string(desc); });
  client_pc.createDataChannel("control");
  client_pc.addTrack(rtc::Description::Video("video", rtc::Description::Direction::RecvOnly));
  client_pc.addTrack(rtc::Description::Audio("audio", rtc::Description::Direction::RecvOnly));
  client_pc.setLocalDescription(rtc::Description::Type::Offer);

  for (int i = 0; i < 40 && client_offer_sdp.empty(); ++i) {
    std::this_thread::sleep_for(std::chrono::milliseconds(15));
  }
  assert(!client_offer_sdp.empty());

  HttpRequest offer_req;
  offer_req.method = "POST";
  offer_req.path = "/api/stream/offer";
  offer_req.body = "{\"viewerId\":\"rx-1\",\"sdp\":\"" + json_escape(client_offer_sdp) +
                   "\",\"type\":\"offer\",\"replace\":true}";
  const HttpResponse offer_resp = http.dispatch_request(offer_req);
  assert(offer_resp.status == 200);
  const std::string token = json_get_string(offer_resp.body, "sessionToken").value_or("");
  const std::string answer_sdp = json_get_string(offer_resp.body, "sdp").value_or("");
  assert(!token.empty());
  assert(answer_sdp.find("v=0") == 0);

  // Stale session token rejected with 409 Conflict
  HttpRequest stale_preset;
  stale_preset.method = "POST";
  stale_preset.path = "/api/stream/preset";
  stale_preset.body = "{\"sessionToken\":\"tok-stale\",\"preset\":\"720p60\"}";
  assert(http.dispatch_request(stale_preset).status == 409);

  // Valid token accepted
  HttpRequest ok_preset;
  ok_preset.method = "POST";
  ok_preset.path = "/api/stream/preset";
  ok_preset.body = "{\"sessionToken\":\"" + token + "\",\"preset\":\"720p60\"}";
  assert(http.dispatch_request(ok_preset).status == 200);

  // Non-replace second viewer gets 409 busy
  host_rtc.set_allow_replace(false);
  HttpRequest busy_offer;
  busy_offer.method = "POST";
  busy_offer.path = "/api/stream/offer";
  busy_offer.body = "{\"viewerId\":\"rx-2\",\"sdp\":\"" + json_escape(client_offer_sdp) +
                    "\",\"type\":\"offer\",\"replace\":false}";
  assert(http.dispatch_request(busy_offer).status == 409);

  // Replace=true with Unified Plan Android/Chrome-style offer (mid:0 PT 102, mid:1 opus 111)
  host_rtc.set_allow_replace(true);
  const std::string unified_offer =
      "v=0\r\n"
      "o=- 123456 2 IN IP4 127.0.0.1\r\n"
      "s=-\r\n"
      "t=0 0\r\n"
      "a=group:BUNDLE 0 1 2\r\n"
      "m=video 9 UDP/TLS/RTP/SAVPF 96 102\r\n"
      "c=IN IP4 0.0.0.0\r\n"
      "a=rtcp:9 IN IP4 0.0.0.0\r\n"
      "a=ice-ufrag:abcd\r\n"
      "a=ice-pwd:abcdefghijklmnopqrstuvwx\r\n"
      "a=fingerprint:sha-256 00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF\r\n"
      "a=setup:actpass\r\n"
      "a=mid:0\r\n"
      "a=recvonly\r\n"
      "a=rtcp-mux\r\n"
      "a=rtpmap:96 VP8/90000\r\n"
      "a=rtpmap:102 H264/90000\r\n"
      "a=fmtp:102 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f\r\n"
      "m=audio 9 UDP/TLS/RTP/SAVPF 111\r\n"
      "c=IN IP4 0.0.0.0\r\n"
      "a=rtcp:9 IN IP4 0.0.0.0\r\n"
      "a=ice-ufrag:abcd\r\n"
      "a=ice-pwd:abcdefghijklmnopqrstuvwx\r\n"
      "a=fingerprint:sha-256 00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF\r\n"
      "a=setup:actpass\r\n"
      "a=mid:1\r\n"
      "a=recvonly\r\n"
      "a=rtcp-mux\r\n"
      "a=rtpmap:111 opus/48000/2\r\n"
      "m=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n"
      "c=IN IP4 0.0.0.0\r\n"
      "a=ice-ufrag:abcd\r\n"
      "a=ice-pwd:abcdefghijklmnopqrstuvwx\r\n"
      "a=fingerprint:sha-256 00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF\r\n"
      "a=setup:actpass\r\n"
      "a=mid:2\r\n"
      "a=sctp-port:5000\r\n";
  HttpRequest replace_offer;
  replace_offer.method = "POST";
  replace_offer.path = "/api/stream/offer";
  replace_offer.body = "{\"viewerId\":\"rx-3\",\"sdp\":\"" + json_escape(unified_offer) +
                       "\",\"type\":\"offer\",\"replace\":true}";
  const HttpResponse replace_resp = http.dispatch_request(replace_offer);
  assert(replace_resp.status == 200);
  const std::string replace_sdp = json_get_string(replace_resp.body, "sdp").value_or("");
  assert(replace_sdp.find("a=mid:0") != std::string::npos);
  assert(replace_sdp.find("a=sendonly") != std::string::npos);
  assert(replace_sdp.find("102") != std::string::npos);

  // 3) Live TCP socket tests: HEAD response & idle preconnect does not block or emit 400
#if defined(__linux__) || defined(__APPLE__)
  auto connect_loopback = [](uint16_t port) -> int {
    const int fd = ::socket(AF_INET, SOCK_STREAM, 0);
    assert(fd >= 0);
    struct sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
    assert(::connect(fd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) == 0);
    return fd;
  };

  auto read_all_with_timeout = [](int fd, int timeout_ms) -> std::string {
    struct timeval tv{};
    tv.tv_sec = timeout_ms / 1000;
    tv.tv_usec = (timeout_ms % 1000) * 1000;
    ::setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    std::string out;
    char buf[1024];
    while (true) {
      const ssize_t n = ::recv(fd, buf, sizeof(buf), 0);
      if (n <= 0) break;
      out.append(buf, static_cast<size_t>(n));
    }
    return out;
  };

  const uint16_t port = http.bound_port();
  assert(port > 0);

  // HEAD /api/stream/info returns 200 OK with Content-Length and empty body
  {
    const int fd = connect_loopback(port);
    const std::string req = "HEAD /api/stream/info HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n";
    assert(::send(fd, req.data(), req.size(), 0) == static_cast<ssize_t>(req.size()));
    const std::string resp = read_all_with_timeout(fd, 1500);
    ::close(fd);
    assert(resp.find("HTTP/1.1 200 OK") == 0);
    assert(resp.find("Content-Length:") != std::string::npos);
    const size_t body_pos = resp.find("\r\n\r\n");
    assert(body_pos != std::string::npos);
    assert(resp.substr(body_pos + 4).empty());
  }

  // Idle 0-byte preconnect socket must NOT block a concurrent GET /api/stream/info
  // and must NOT receive a 400 Bad Request when closed.
  {
    const int idle_fd = connect_loopback(port);
    const int get_fd = connect_loopback(port);
    const auto t0 = std::chrono::steady_clock::now();
    const std::string req = "GET /api/stream/info HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n";
    assert(::send(get_fd, req.data(), req.size(), 0) == static_cast<ssize_t>(req.size()));
    const std::string get_resp = read_all_with_timeout(get_fd, 1500);
    const auto elapsed_ms =
        std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0)
            .count();
    ::close(get_fd);
    assert(get_resp.find("HTTP/1.1 200 OK") == 0);
    assert(get_resp.find("\"hostId\":\"ph-loop\"") != std::string::npos);
    assert(elapsed_ms < 1000);

    const std::string idle_resp = read_all_with_timeout(idle_fd, 3500);
    ::close(idle_fd);
    assert(idle_resp.empty());
  }
#endif

  http.stop();
  host_rtc.close_active_session();

  std::cout << "PASS: test_transport (SDP offer/answer loopback + session token + busy 409 + unified replace + concurrent HTTP/HEAD)"
            << std::endl;
  return 0;
}
