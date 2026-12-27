#include "http_signal_server.hpp"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <vector>

#if defined(__linux__) || defined(__APPLE__)
#include <arpa/inet.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>
#endif

namespace playhouse::stream {

namespace {

constexpr int kMaxConcurrentClients = 16;
constexpr int kClientReadDeadlineMs = 3000;
constexpr int kClientPollSliceMs = 100;
constexpr int kClientSendTimeoutSec = 5;

struct ClientCounterGuard {
  std::atomic<int>& counter;
  ~ClientCounterGuard() { counter.fetch_sub(1); }
};

std::string resolve_session_token(const HttpRequest& req) {
  auto it = req.headers.find("x-session-token");
  if (it != req.headers.end() && !it->second.empty()) return it->second;
  const std::string from_body = json_get_string(req.body, "sessionToken").value_or("");
  if (!from_body.empty()) return from_body;
  return get_query_param(req.query, "sessionToken");
}

std::string serialize_candidates_array(const std::vector<std::string>& items) {
  std::ostringstream oss;
  oss << "[";
  for (size_t i = 0; i < items.size(); ++i) {
    if (i > 0) oss << ",";
    oss << items[i];
  }
  oss << "]";
  return oss.str();
}

} // namespace

HttpSignalServer::~HttpSignalServer() {
  stop();
}

bool HttpSignalServer::start(uint16_t port, const std::string& static_dir,
                             SignalServerCallbacks callbacks) {
  stop();
  static_dir_ = static_dir;
  callbacks_ = std::move(callbacks);

#if defined(__linux__) || defined(__APPLE__)
  const int fd = ::socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) return false;

  int opt = 1;
  ::setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));

  struct sockaddr_in addr{};
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = INADDR_ANY;
  addr.sin_port = htons(port);

  if (::bind(fd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) < 0) {
    ::close(fd);
    return false;
  }
  if (::listen(fd, 16) < 0) {
    ::close(fd);
    return false;
  }

  socklen_t len = sizeof(addr);
  if (::getsockname(fd, reinterpret_cast<struct sockaddr*>(&addr), &len) == 0) {
    bound_port_.store(ntohs(addr.sin_port));
  } else {
    bound_port_.store(port);
  }

  listen_fd_ = fd;
  stop_requested_.store(false);
  running_.store(true);
  thread_ = std::thread(&HttpSignalServer::accept_loop, this);
  return true;
#else
  (void)port;
  return false;
#endif
}

void HttpSignalServer::stop() {
  if (running_.load()) {
    stop_requested_.store(true);
    if (thread_.joinable()) thread_.join();
    running_.store(false);
  }
#if defined(__linux__) || defined(__APPLE__)
  if (listen_fd_ >= 0) {
    ::close(listen_fd_);
    listen_fd_ = -1;
  }
#endif
  // Wait briefly for detached client workers to exit before callbacks_ is destroyed.
  for (int i = 0; i < 200 && active_clients_.load() > 0; ++i) {
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }
  bound_port_.store(0);
}

HttpResponse HttpSignalServer::dispatch_request(const HttpRequest& req) const {
  if (req.method == "OPTIONS") {
    return HttpResponse{204, "No Content", "text/plain", "", {}};
  }

  if (req.method == "HEAD") {
    HttpRequest get_req = req;
    get_req.method = "GET";
    HttpResponse resp = dispatch_request(get_req);
    resp.head_only = true;
    return resp;
  }

  if (req.method == "GET" && req.path == "/api/stream/info") {
    if (!callbacks_.get_info_json) {
      return HttpResponse{503, "Service Unavailable", "application/json",
                          "{\"error\":\"unavailable\"}", {}};
    }
    return HttpResponse{200, "OK", "application/json", callbacks_.get_info_json(), {}};
  }

  if (req.method == "POST" && req.path == "/api/stream/offer") {
    if (!callbacks_.handle_offer) {
      return HttpResponse{503, "Service Unavailable", "application/json",
                          "{\"error\":\"unavailable\"}", {}};
    }
    OfferRequest offer;
    offer.viewer_id = json_get_string(req.body, "viewerId").value_or("rx-viewer");
    offer.viewer_name = json_get_string(req.body, "viewerName").value_or("Receiver");
    offer.sdp = json_get_string(req.body, "sdp").value_or("");
    offer.type = json_get_string(req.body, "type").value_or("offer");
    offer.preset = json_get_string(req.body, "preset").value_or("");
    offer.replace = json_get_bool(req.body, "replace").value_or(true);

    const OfferResult res = callbacks_.handle_offer(offer);
    if (res.busy_conflict) {
      return HttpResponse{
          409,
          "Conflict",
          "application/json",
          "{\"error\":\"busy\",\"busy\":true,\"canReplace\":true}",
          {},
      };
    }
    if (!res.ok) {
      std::ostringstream oss;
      oss << "{\"error\":\"" << json_escape(res.error.empty() ? "offer-failed" : res.error) << "\"}";
      return HttpResponse{400, "Bad Request", "application/json", oss.str(), {}};
    }
    std::ostringstream oss;
    oss << "{\"sessionToken\":\"" << json_escape(res.session_token)
        << "\",\"type\":\"answer\""
        << ",\"sdp\":\"" << json_escape(res.answer_sdp) << "\""
        << ",\"preset\":\"" << json_escape(offer.preset.empty() ? "1080p60" : offer.preset) << "\""
        << ",\"iceCandidates\":" << serialize_candidates_array(res.ice_candidates_json)
        << "}";
    return HttpResponse{200, "OK", "application/json", oss.str(), {}};
  }

  if (req.method == "GET" && req.path == "/api/stream/answer") {
    const std::string token = resolve_session_token(req);
    std::string sdp;
    std::vector<std::string> cands;
    bool mismatch = false;
    if (!callbacks_.get_answer || !callbacks_.get_answer(token, sdp, cands, mismatch)) {
      if (mismatch) {
        return HttpResponse{409, "Conflict", "application/json",
                            "{\"error\":\"replaced\"}", {}};
      }
      return HttpResponse{404, "Not Found", "application/json",
                          "{\"error\":\"no-answer\"}", {}};
    }
    std::ostringstream oss;
    oss << "{\"sessionToken\":\"" << json_escape(token)
        << "\",\"type\":\"answer\",\"sdp\":\"" << json_escape(sdp)
        << "\",\"iceCandidates\":" << serialize_candidates_array(cands) << "}";
    return HttpResponse{200, "OK", "application/json", oss.str(), {}};
  }

  if (req.method == "POST" && req.path == "/api/stream/ice") {
    const std::string token = resolve_session_token(req);
    const std::string cand = json_get_string(req.body, "candidate").value_or("");
    const std::string mid = json_get_string(req.body, "sdpMid").value_or("0");
    const int mline = static_cast<int>(json_get_number(req.body, "sdpMLineIndex").value_or(0));
    bool mismatch = false;
    const bool ok = callbacks_.add_ice && callbacks_.add_ice(token, cand, mid, mline, mismatch);
    if (mismatch) {
      return HttpResponse{409, "Conflict", "application/json",
                          "{\"error\":\"replaced\"}", {}};
    }
    if (!ok) {
      return HttpResponse{400, "Bad Request", "application/json",
                          "{\"error\":\"invalid-ice\"}", {}};
    }
    return HttpResponse{200, "OK", "application/json", "{\"ok\":true,\"iceCandidates\":[]}", {}};
  }

  if (req.method == "POST" && req.path == "/api/stream/preset") {
    const std::string token = resolve_session_token(req);
    const std::string preset = normalize_quality_preset(json_get_string(req.body, "preset").value_or(""));
    if (preset.empty()) {
      return HttpResponse{400, "Bad Request", "application/json",
                          "{\"error\":\"invalid-preset\"}", {}};
    }
    bool mismatch = false;
    const std::string body =
        callbacks_.set_preset ? callbacks_.set_preset(token, preset, mismatch) : "";
    if (mismatch) {
      return HttpResponse{409, "Conflict", "application/json",
                          "{\"error\":\"replaced\"}", {}};
    }
    if (body.empty()) {
      return HttpResponse{400, "Bad Request", "application/json",
                          "{\"error\":\"preset-rejected\"}", {}};
    }
    return HttpResponse{200, "OK", "application/json", body, {}};
  }

  if (req.method == "GET" && !static_dir_.empty()) {
    return try_serve_static(req.path);
  }

  return HttpResponse{404, "Not Found", "application/json", "{\"error\":\"not-found\"}", {}};
}

HttpResponse HttpSignalServer::try_serve_static(const std::string& path) const {
  if (path.find("..") != std::string::npos) {
    return HttpResponse{403, "Forbidden", "application/json", "{\"error\":\"forbidden\"}", {}};
  }
  std::filesystem::path root = std::filesystem::path(static_dir_);
  std::string rel = (path == "/" || path.empty()) ? "index.html" : path.substr(1);
  std::filesystem::path full = root / rel;
  if (!std::filesystem::is_regular_file(full)) {
    full = root / "index.html";
    if (!std::filesystem::is_regular_file(full)) {
      return HttpResponse{404, "Not Found", "application/json", "{\"error\":\"not-found\"}", {}};
    }
  }
  std::ifstream in(full, std::ios::binary);
  if (!in) {
    return HttpResponse{404, "Not Found", "application/json", "{\"error\":\"not-found\"}", {}};
  }
  std::ostringstream buf;
  buf << in.rdbuf();
  return HttpResponse{200, "OK", guess_mime_type(full.string()), buf.str(), {}};
}

void HttpSignalServer::accept_loop() {
#if defined(__linux__) || defined(__APPLE__)
  while (!stop_requested_.load()) {
    struct pollfd pfd{};
    pfd.fd = listen_fd_;
    pfd.events = POLLIN;
    const int pr = ::poll(&pfd, 1, 100);
    if (pr <= 0 || !(pfd.revents & POLLIN)) continue;

    struct sockaddr_in cli{};
    socklen_t cli_len = sizeof(cli);
    const int client_fd = ::accept(listen_fd_, reinterpret_cast<struct sockaddr*>(&cli), &cli_len);
    if (client_fd < 0) continue;

    if (active_clients_.load() >= kMaxConcurrentClients) {
      handle_client_fd(client_fd);
      ::close(client_fd);
      continue;
    }

    active_clients_.fetch_add(1);
    std::thread([this, client_fd]() {
      ClientCounterGuard guard{active_clients_};
      handle_client_fd(client_fd);
      ::close(client_fd);
    }).detach();
  }
#endif
}

void HttpSignalServer::handle_client_fd(int client_fd) {
#if defined(__linux__) || defined(__APPLE__)
  struct timeval snd_tv{};
  snd_tv.tv_sec = kClientSendTimeoutSec;
  snd_tv.tv_usec = 0;
  ::setsockopt(client_fd, SOL_SOCKET, SO_SNDTIMEO, &snd_tv, sizeof(snd_tv));

  std::string raw;
  raw.reserve(4096);
  char buf[4096];
  size_t expected_total = 0;
  const auto deadline =
      std::chrono::steady_clock::now() + std::chrono::milliseconds(kClientReadDeadlineMs);

  while (raw.size() < 262144 && !stop_requested_.load()) {
    const auto now = std::chrono::steady_clock::now();
    if (now >= deadline) break;
    const auto remaining_ms =
        std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count();
    const int wait_ms = static_cast<int>(std::min<int64_t>(kClientPollSliceMs, std::max<int64_t>(1, remaining_ms)));

    struct pollfd pfd{};
    pfd.fd = client_fd;
    pfd.events = POLLIN;
    const int pr = ::poll(&pfd, 1, wait_ms);
    if (pr < 0) break;
    if (pr == 0) continue;
    const ssize_t n = ::recv(client_fd, buf, sizeof(buf), 0);
    if (n <= 0) break;
    raw.append(buf, static_cast<size_t>(n));

    if (expected_total == 0) {
      const size_t hdr_end = raw.find("\r\n\r\n");
      if (hdr_end != std::string::npos) {
        const auto partial = parse_http_request(raw);
        size_t content_len = 0;
        if (partial.has_value()) {
          auto it = partial->headers.find("content-length");
          if (it != partial->headers.end()) {
            content_len = static_cast<size_t>(std::max(0, std::atoi(it->second.c_str())));
          }
        }
        expected_total = hdr_end + 4 + content_len;
      }
    }
    if (expected_total > 0 && raw.size() >= expected_total) break;
  }

  // Silently close idle / speculative preconnect sockets that never sent bytes.
  if (raw.empty()) return;

  const auto req = parse_http_request(raw);
  const HttpResponse resp = req.has_value()
                                ? dispatch_request(*req)
                                : HttpResponse{400, "Bad Request", "application/json",
                                               "{\"error\":\"malformed-http\"}", {}};
  const std::string wire = serialize_http_response(resp);
  size_t sent = 0;
  while (sent < wire.size()) {
    const ssize_t n = ::send(client_fd, wire.data() + sent, wire.size() - sent, MSG_NOSIGNAL);
    if (n <= 0) break;
    sent += static_cast<size_t>(n);
  }
#else
  (void)client_fd;
#endif
}

} // namespace playhouse::stream
