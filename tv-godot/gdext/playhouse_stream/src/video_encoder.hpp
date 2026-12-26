#pragma once

#include "stream_protocol_core.hpp"

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

struct AVCodecContext;
struct AVBufferRef;
struct AVFrame;
struct AVPacket;
struct SwsContext;

namespace playhouse::stream {

struct EncodedVideoUnit {
  std::vector<uint8_t> annex_b;
  int64_t pts_us = 0;
  bool is_keyframe = false;
  int width = 0;
  int height = 0;
};

using VideoPacketCallback = std::function<void(const EncodedVideoUnit& unit)>;

class VideoEncoder {
 public:
  VideoEncoder() = default;
  ~VideoEncoder();

  VideoEncoder(const VideoEncoder&) = delete;
  VideoEncoder& operator=(const VideoEncoder&) = delete;

  bool start(const std::string& preset, VideoPacketCallback on_packet);
  void stop();
  bool is_running() const { return running_.load(); }

  // Non-blocking enqueue into the bounded 2-slot ring.
  void push_rgba(const uint8_t* rgba, size_t byte_count, int width, int height, int64_t pts_us,
                 bool is_bgra = false);

  void set_quality_preset(const std::string& preset);
  void request_keyframe();
  void report_network_feedback(int rtt_ms, double packet_loss_pct);

  std::string encoder_name() const;
  std::string active_preset() const;
  int active_width() const { return active_width_.load(); }
  int active_height() const { return active_height_.load(); }
  int active_fps() const { return active_fps_.load(); }
  int active_bitrate_kbps() const { return active_bitrate_bps_.load() / 1000; }
  uint64_t dropped_frames() const { return ring_.dropped_frames(); }
  uint64_t encoded_frames() const { return encoded_frames_.load(); }

  // Synchronous encode helper used by standalone unit tests (no thread spin-up required).
  bool open_sync(const std::string& preset, int force_width = 0, int force_height = 0);
  bool encode_rgba_sync(const uint8_t* rgba, size_t byte_count, int width, int height,
                        int64_t pts_us, bool force_idr, std::vector<EncodedVideoUnit>& out_units);
  void close_sync();

 private:
  void worker_loop();
  bool open_codec(const QualityPresetSpec& spec);
  bool try_open_encoder_by_name(const char* name, const QualityPresetSpec& spec);
  void close_codec();
  bool ensure_scaler(int src_w, int src_h, int src_pix_fmt, int dst_w, int dst_h, int dst_pix_fmt);
  bool encode_frame_internal(const FrameSlot& slot, std::vector<EncodedVideoUnit>& out_units);
  void drain_packets(std::vector<EncodedVideoUnit>& out_units);

  BoundedFrameRing ring_;
  VideoPacketCallback on_packet_;

  std::atomic<bool> running_{false};
  std::atomic<bool> stop_requested_{false};
  std::mutex wake_mutex_;
  std::condition_variable wake_cv_;
  std::thread worker_;

  mutable std::mutex state_mutex_;
  std::string requested_preset_ = "1080p60";
  std::string encoder_name_;
  bool auto_high_ = false;
  bool reconfig_pending_ = false;
  int good_feedback_ticks_ = 0;
  int bad_feedback_ticks_ = 0;

  std::atomic<int> active_width_{1920};
  std::atomic<int> active_height_{1080};
  std::atomic<int> active_fps_{60};
  std::atomic<int> active_bitrate_bps_{12'000'000};
  std::atomic<uint64_t> encoded_frames_{0};
  int64_t frame_counter_ = 0;

  AVCodecContext* ctx_ = nullptr;
  AVBufferRef* vaapi_device_ = nullptr;
  AVFrame* sw_frame_ = nullptr;
  AVFrame* hw_frame_ = nullptr;
  AVPacket* pkt_ = nullptr;
  SwsContext* sws_ = nullptr;
  int sws_src_w_ = 0;
  int sws_src_h_ = 0;
  int sws_src_fmt_ = -1;
  int sws_dst_w_ = 0;
  int sws_dst_h_ = 0;
  int sws_dst_fmt_ = -1;
};

} // namespace playhouse::stream
