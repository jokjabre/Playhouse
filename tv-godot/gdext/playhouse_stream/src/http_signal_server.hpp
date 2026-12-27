#pragma once

#include "stream_protocol_core.hpp"
#include "webrtc_session.hpp"

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <thread>

namespace playhouse::stream {

struct SignalServerCallbacks {
  std::function<std::string()> get_info_json;
  std::function<OfferResult(const OfferRequest& req)> handle_offer;
  std::function<bool(const std::string& token, const std::string& cand, const std::string& mid,
                     int mline, bool& mismatch)> add_ice;
  std::function<bool(const std::string& token, std::string& sdp,
                     std::vector<std::string>& candidates_json, bool& mismatch)> get_answer;
  std::function<std::string(const std::string& token, const std::string& preset,
                            bool& mismatch)> set_preset;
};

class HttpSignalServer {
 public:
  HttpSignalServer() = default;
  ~HttpSignalServer();

  HttpSignalServer(const HttpSignalServer&) = delete;
  HttpSignalServer& operator=(const HttpSignalServer&) = delete;

  bool start(uint16_t port, const std::string& static_dir, SignalServerCallbacks callbacks);
  void stop();
  bool is_running() const { return running_.load(); }
  uint16_t bound_port() const { return bound_port_.load(); }

  // Exposed for loopback/unit testing without opening a socket.
  HttpResponse dispatch_request(const HttpRequest& req) const;

 private:
  void accept_loop();
  void handle_client_fd(int client_fd);
  HttpResponse try_serve_static(const std::string& path) const;

  std::atomic<bool> running_{false};
  std::atomic<bool> stop_requested_{false};
  std::atomic<uint16_t> bound_port_{0};
  std::atomic<int> active_clients_{0};
  int listen_fd_ = -1;
  std::string static_dir_;
  SignalServerCallbacks callbacks_;
  std::thread thread_;
};

} // namespace playhouse::stream
