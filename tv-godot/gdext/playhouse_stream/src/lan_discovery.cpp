#include "lan_discovery.hpp"

#include <algorithm>
#include <chrono>
#include <cstring>
#include <string>
#include <vector>

#if defined(__linux__) || defined(__APPLE__)
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>
#endif

namespace playhouse::stream {

namespace {

constexpr const char* kMdnsMulticastIp = "224.0.0.251";
constexpr uint16_t kMdnsPort = 5353;

#if defined(__linux__) || defined(__APPLE__)
std::vector<struct in_addr> collect_broadcast_ipv4_addrs() {
  std::vector<struct in_addr> addrs;
  struct in_addr limited{};
  inet_pton(AF_INET, "255.255.255.255", &limited);
  addrs.push_back(limited);

  struct ifaddrs* ifaddr = nullptr;
  if (::getifaddrs(&ifaddr) != 0) return addrs;
  for (auto* ifa = ifaddr; ifa != nullptr; ifa = ifa->ifa_next) {
    if (!ifa->ifa_broadaddr || ifa->ifa_broadaddr->sa_family != AF_INET) continue;
    if ((ifa->ifa_flags & IFF_UP) == 0 || (ifa->ifa_flags & IFF_LOOPBACK) != 0) continue;
    if ((ifa->ifa_flags & IFF_BROADCAST) == 0) continue;
    const auto* sin = reinterpret_cast<const struct sockaddr_in*>(ifa->ifa_broadaddr);
    if (sin->sin_addr.s_addr == 0) continue;
    const bool exists = std::any_of(addrs.begin(), addrs.end(), [&](const struct in_addr& a) {
      return a.s_addr == sin->sin_addr.s_addr;
    });
    if (!exists) addrs.push_back(sin->sin_addr);
  }
  ::freeifaddrs(ifaddr);
  return addrs;
}
#endif

} // namespace

LanDiscovery::~LanDiscovery() {
  stop();
}

bool LanDiscovery::start(uint16_t udp_port, std::function<BeaconInfo()> info_provider) {
  stop();
  udp_port_ = udp_port;
  info_provider_ = std::move(info_provider);
  stop_requested_.store(false);
  running_.store(true);
  thread_ = std::thread(&LanDiscovery::run_loop, this);
  return true;
}

void LanDiscovery::stop() {
  if (!running_.load()) return;
  stop_requested_.store(true);
  if (thread_.joinable()) thread_.join();
  running_.store(false);
}

void LanDiscovery::run_loop() {
#if defined(__linux__) || defined(__APPLE__)
  const int bcast_fd = ::socket(AF_INET, SOCK_DGRAM, 0);
  if (bcast_fd >= 0) {
    int yes = 1;
    ::setsockopt(bcast_fd, SOL_SOCKET, SO_BROADCAST, &yes, sizeof(yes));
  }

  const int mdns_fd = ::socket(AF_INET, SOCK_DGRAM, 0);
  if (mdns_fd >= 0) {
    int reuse = 1;
    ::setsockopt(mdns_fd, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
#ifdef SO_REUSEPORT
    ::setsockopt(mdns_fd, SOL_SOCKET, SO_REUSEPORT, &reuse, sizeof(reuse));
#endif
    struct sockaddr_in maddr{};
    maddr.sin_family = AF_INET;
    maddr.sin_addr.s_addr = INADDR_ANY;
    maddr.sin_port = htons(kMdnsPort);
    if (::bind(mdns_fd, reinterpret_cast<struct sockaddr*>(&maddr), sizeof(maddr)) == 0) {
      struct ip_mreq mreq{};
      inet_pton(AF_INET, kMdnsMulticastIp, &mreq.imr_multiaddr);
      mreq.imr_interface.s_addr = INADDR_ANY;
      ::setsockopt(mdns_fd, IPPROTO_IP, IP_ADD_MEMBERSHIP, &mreq, sizeof(mreq));
    }
  }

  struct sockaddr_in bcast_dst{};
  bcast_dst.sin_family = AF_INET;
  bcast_dst.sin_port = htons(udp_port_);
  inet_pton(AF_INET, "255.255.255.255", &bcast_dst.sin_addr);

  struct sockaddr_in mdns_dst{};
  mdns_dst.sin_family = AF_INET;
  mdns_dst.sin_port = htons(kMdnsPort);
  inet_pton(AF_INET, kMdnsMulticastIp, &mdns_dst.sin_addr);

  auto last_announce = std::chrono::steady_clock::now() - std::chrono::seconds(2);
  uint8_t recv_buf[2048];

  while (!stop_requested_.load()) {
    const auto now = std::chrono::steady_clock::now();
    if (now - last_announce >= std::chrono::seconds(1) && info_provider_) {
      last_announce = now;
      const BeaconInfo info = info_provider_();
      if (bcast_fd >= 0) {
        const std::string json = serialize_beacon_json(info);
        for (const auto& baddr : collect_broadcast_ipv4_addrs()) {
          bcast_dst.sin_addr = baddr;
          ::sendto(bcast_fd, json.data(), json.size(), 0,
                   reinterpret_cast<struct sockaddr*>(&bcast_dst), sizeof(bcast_dst));
        }
      }
      if (mdns_fd >= 0) {
        const auto pkt = build_mdns_announce_packet(info);
        ::sendto(mdns_fd, pkt.data(), pkt.size(), 0,
                 reinterpret_cast<struct sockaddr*>(&mdns_dst), sizeof(mdns_dst));
      }
    }

    if (mdns_fd >= 0) {
      struct pollfd pfd{};
      pfd.fd = mdns_fd;
      pfd.events = POLLIN;
      if (::poll(&pfd, 1, 100) > 0 && (pfd.revents & POLLIN)) {
        const ssize_t n = ::recvfrom(mdns_fd, recv_buf, sizeof(recv_buf), 0, nullptr, nullptr);
        if (n > 0 && is_mdns_playhouse_query(recv_buf, static_cast<size_t>(n)) && info_provider_) {
          const auto pkt = build_mdns_announce_packet(info_provider_());
          ::sendto(mdns_fd, pkt.data(), pkt.size(), 0,
                   reinterpret_cast<struct sockaddr*>(&mdns_dst), sizeof(mdns_dst));
        }
      }
    } else {
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }
  }

  if (bcast_fd >= 0) ::close(bcast_fd);
  if (mdns_fd >= 0) ::close(mdns_fd);
#endif
}

} // namespace playhouse::stream
