#include "audio_encoder.hpp"
#include "stream_protocol_core.hpp"
#include "video_encoder.hpp"

#include <cassert>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <vector>

using namespace playhouse::stream;

int main() {
  // 1) Synthetic RGBA frames encode to valid H.264 Annex-B NALUs (SPS/PPS/IDR)
  const int w = 320;
  const int h = 180;
  VideoEncoder venc;
  assert(venc.open_sync("720p60", w, h));
  std::cout << "VideoEncoder opened: " << venc.encoder_name() << std::endl;

  std::vector<uint8_t> rgba(static_cast<size_t>(w) * static_cast<size_t>(h) * 4, 0);
  bool saw_sps_pps = false;
  bool saw_idr = false;
  std::vector<EncodedVideoUnit> units;

  for (int f = 0; f < 10; ++f) {
    for (size_t i = 0; i < rgba.size(); i += 4) {
      rgba[i + 0] = static_cast<uint8_t>((i + f * 17) & 0xFF);
      rgba[i + 1] = static_cast<uint8_t>((f * 29) & 0xFF);
      rgba[i + 2] = 0x80;
      rgba[i + 3] = 0xFF;
    }
    const bool ok = venc.encode_rgba_sync(rgba.data(), rgba.size(), w, h, f * 16667LL, f == 0, units);
    assert(ok);
    for (const auto& u : units) {
      const auto nalus = parse_annex_b_nalus(u.annex_b.data(), u.annex_b.size());
      if (has_h264_sps_pps(nalus)) saw_sps_pps = true;
      if (has_h264_idr_nalu(nalus)) saw_idr = true;
    }
  }
  venc.close_sync();
  assert(saw_sps_pps);
  assert(saw_idr);

  // 2) 48 kHz stereo PCM sine wave encodes to valid Opus packets
  AudioEncoder aenc;
  assert(aenc.start(nullptr));
  const size_t frames = kAudioFrameSamples * 3;
  std::vector<float> pcm(frames * 2, 0.0f);
  for (size_t i = 0; i < frames; ++i) {
    const float sample = 0.25f * std::sin(2.0f * 3.14159265f * 440.0f * static_cast<float>(i) / 48000.0f);
    pcm[i * 2 + 0] = sample;
    pcm[i * 2 + 1] = sample;
  }
  std::vector<EncodedAudioPacket> audio_pkts;
  assert(aenc.encode_stereo_f32_sync(pcm.data(), pcm.size(), 48000, audio_pkts));
  assert(audio_pkts.size() == 3);
  for (const auto& p : audio_pkts) {
    assert(!p.opus.empty());
  }
  aenc.stop();

  std::cout << "PASS: test_encoders (H.264 SPS/PPS/IDR + 3 Opus packets)" << std::endl;
  return 0;
}
