#pragma once

#include "stream_protocol_core.hpp"

#include <cstdint>
#include <functional>
#include <mutex>
#include <vector>

struct OpusEncoder;

namespace playhouse::stream {

struct EncodedAudioPacket {
  std::vector<uint8_t> opus;
  int64_t pts_us = 0;
  int sample_count = kAudioFrameSamples;
};

using AudioPacketCallback = std::function<void(const EncodedAudioPacket& packet)>;

class AudioEncoder {
 public:
  AudioEncoder() = default;
  ~AudioEncoder();

  AudioEncoder(const AudioEncoder&) = delete;
  AudioEncoder& operator=(const AudioEncoder&) = delete;

  bool start(AudioPacketCallback on_packet);
  void stop();
  bool is_running() const;

  // Accepts interleaved stereo float32 PCM samples; resamples simply if sample_rate != 48000.
  void push_stereo_f32(const float* samples, size_t float_count, int sample_rate);

  // Synchronous encode helper used by standalone unit tests.
  bool encode_stereo_f32_sync(const float* samples, size_t float_count, int sample_rate,
                              std::vector<EncodedAudioPacket>& out_packets);

 private:
  void encode_available_frames(std::vector<EncodedAudioPacket>& out_packets);

  mutable std::mutex mutex_;
  OpusEncoder* encoder_ = nullptr;
  AudioPacketCallback on_packet_;
  std::vector<float> fifo_;
  int64_t total_samples_out_ = 0;
};

} // namespace playhouse::stream
