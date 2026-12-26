#include "http_signal_server.hpp"
#include "stream_protocol_core.hpp"
#include "webrtc_session.hpp"

#include <cassert>
#include <chrono>
#include <iostream>
#include <string>
#include <thread>

#include <rtc/rtc.hpp>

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

  http.stop();
  host_rtc.close_active_session();

  std::cout << "PASS: test_transport (SDP offer/answer loopback + session token + busy 409)"
            << std::endl;
  return 0;
}
