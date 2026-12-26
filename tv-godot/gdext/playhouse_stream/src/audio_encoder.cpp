#include "audio_encoder.hpp"

#include <algorithm>
#include <cmath>
#include <opus/opus.h>

namespace playhouse::stream {

namespace {

constexpr size_t kFrameFloats = static_cast<size_t>(kAudioFrameSamples) * kAudioChannels;
constexpr size_t kMaxOpusPacketBytes = 4000;

void append_resampled_stereo(const float* src, size_t src_frames, int src_rate,
                             std::vector<float>& dst) {
  if (src_rate <= 0 || src_frames == 0) return;
  if (src_rate == kAudioSampleRate) {
    dst.insert(dst.end(), src, src + src_frames * 2);
    return;
  }
  const double ratio = static_cast<double>(kAudioSampleRate) / static_cast<double>(src_rate);
  const size_t dst_frames = std::max<size_t>(1, static_cast<size_t>(std::llround(src_frames * ratio)));
  dst.reserve(dst.size() + dst_frames * 2);
  for (size_t i = 0; i < dst_frames; ++i) {
    const double src_pos = static_cast<double>(i) / ratio;
    const size_t i0 = std::min(src_frames - 1, static_cast<size_t>(src_pos));
    const size_t i1 = std::min(src_frames - 1, i0 + 1);
    const float t = static_cast<float>(src_pos - static_cast<double>(i0));
    const float l = src[i0 * 2] * (1.0f - t) + src[i1 * 2] * t;
    const float r = src[i0 * 2 + 1] * (1.0f - t) + src[i1 * 2 + 1] * t;
    dst.push_back(std::clamp(l, -1.0f, 1.0f));
    dst.push_back(std::clamp(r, -1.0f, 1.0f));
  }
}

} // namespace

AudioEncoder::~AudioEncoder() {
  stop();
}

bool AudioEncoder::start(AudioPacketCallback on_packet) {
  stop();
  int err = OPUS_OK;
  OpusEncoder* enc = opus_encoder_create(kAudioSampleRate, kAudioChannels,
                                         OPUS_APPLICATION_RESTRICTED_LOWDELAY, &err);
  if (err != OPUS_OK || !enc) {
    if (enc) opus_encoder_destroy(enc);
    return false;
  }
  opus_encoder_ctl(enc, OPUS_SET_BITRATE(kAudioBitrateBps));
  opus_encoder_ctl(enc, OPUS_SET_COMPLEXITY(5));
  opus_encoder_ctl(enc, OPUS_SET_SIGNAL(OPUS_SIGNAL_MUSIC));

  std::lock_guard<std::mutex> lock(mutex_);
  encoder_ = enc;
  on_packet_ = std::move(on_packet);
  fifo_.clear();
  fifo_.reserve(kFrameFloats * 4);
  total_samples_out_ = 0;
  return true;
}

void AudioEncoder::stop() {
  std::lock_guard<std::mutex> lock(mutex_);
  if (encoder_) {
    opus_encoder_destroy(encoder_);
    encoder_ = nullptr;
  }
  on_packet_ = nullptr;
  fifo_.clear();
  total_samples_out_ = 0;
}

bool AudioEncoder::is_running() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return encoder_ != nullptr;
}

void AudioEncoder::push_stereo_f32(const float* samples, size_t float_count, int sample_rate) {
  if (!samples || float_count < 2) return;
  std::vector<EncodedAudioPacket> packets;
  AudioPacketCallback cb;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!encoder_) return;
    append_resampled_stereo(samples, float_count / 2, sample_rate, fifo_);
    encode_available_frames(packets);
    cb = on_packet_;
  }
  if (cb) {
    for (const auto& pkt : packets) cb(pkt);
  }
}

bool AudioEncoder::encode_stereo_f32_sync(const float* samples, size_t float_count, int sample_rate,
                                          std::vector<EncodedAudioPacket>& out_packets) {
  out_packets.clear();
  if (!samples || float_count < 2) return false;
  std::lock_guard<std::mutex> lock(mutex_);
  if (!encoder_) return false;
  append_resampled_stereo(samples, float_count / 2, sample_rate, fifo_);
  encode_available_frames(out_packets);
  return true;
}

void AudioEncoder::encode_available_frames(std::vector<EncodedAudioPacket>& out_packets) {
  std::vector<uint8_t> buf(kMaxOpusPacketBytes);
  while (fifo_.size() >= kFrameFloats) {
    const opus_int32 nbytes = opus_encode_float(
        encoder_, fifo_.data(), kAudioFrameSamples, buf.data(),
        static_cast<opus_int32>(buf.size()));
    if (nbytes > 0) {
      EncodedAudioPacket pkt;
      pkt.opus.assign(buf.begin(), buf.begin() + nbytes);
      pkt.pts_us = (total_samples_out_ * 1'000'000LL) / kAudioSampleRate;
      pkt.sample_count = kAudioFrameSamples;
      out_packets.push_back(std::move(pkt));
    }
    total_samples_out_ += kAudioFrameSamples;
    fifo_.erase(fifo_.begin(), fifo_.begin() + static_cast<ptrdiff_t>(kFrameFloats));
  }
}

} // namespace playhouse::stream
