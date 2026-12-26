#pragma once

#include "stream_protocol_core.hpp"

#include <atomic>
#include <cstdint>
#include <functional>
#include <thread>

namespace playhouse::stream {

class LanDiscovery {
 public:
  LanDiscovery() = default;
  ~LanDiscovery();

  LanDiscovery(const LanDiscovery&) = delete;
  LanDiscovery& operator=(const LanDiscovery&) = delete;

  bool start(uint16_t udp_port, std::function<BeaconInfo()> info_provider);
  void stop();
  bool is_running() const { return running_.load(); }

 private:
  void run_loop();

  std::atomic<bool> running_{false};
  std::atomic<bool> stop_requested_{false};
  uint16_t udp_port_ = kDefaultDiscoveryUdpPort;
  std::function<BeaconInfo()> info_provider_;
  std::thread thread_;
};

} // namespace playhouse::stream
