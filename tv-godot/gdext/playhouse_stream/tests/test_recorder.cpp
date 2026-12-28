#include "video_file_recorder.hpp"

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

extern "C" {
#include <libavformat/avformat.h>
}

using namespace playhouse::stream;

namespace {

int g_failures = 0;

void expect(bool cond, const std::string& msg) {
  if (!cond) {
    std::cerr << "FAIL: " << msg << "\n";
    ++g_failures;
  }
}

void fill_test_frame(std::vector<uint8_t>& buf, int w, int h, int idx, bool is_bgra) {
  buf.resize(static_cast<size_t>(w) * static_cast<size_t>(h) * 4);
  for (int y = 0; y < h; ++y) {
    for (int x = 0; x < w; ++x) {
      const size_t i = (static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4;
      const uint8_t r = static_cast<uint8_t>((x * 255 / w + idx * 9) & 0xFF);
      const uint8_t g = static_cast<uint8_t>((y * 255 / h + idx * 5) & 0xFF);
      const uint8_t b = static_cast<uint8_t>(((x ^ y) + idx * 13) & 0xFF);
      if (is_bgra) {
        buf[i + 0] = b;
        buf[i + 1] = g;
        buf[i + 2] = r;
        buf[i + 3] = 255;
      } else {
        buf[i + 0] = r;
        buf[i + 1] = g;
        buf[i + 2] = b;
        buf[i + 3] = 255;
      }
    }
  }
}

void fill_sine_stereo(std::vector<float>& buf, int frames, int sample_rate, int offset) {
  buf.resize(static_cast<size_t>(frames) * 2);
  constexpr double kTwoPi = 6.283185307179586;
  for (int i = 0; i < frames; ++i) {
    const double t = static_cast<double>(offset + i) / static_cast<double>(sample_rate);
    const float l = static_cast<float>(0.25 * std::sin(kTwoPi * 440.0 * t));
    const float r = static_cast<float>(0.25 * std::sin(kTwoPi * 554.37 * t));
    buf[static_cast<size_t>(i) * 2 + 0] = l;
    buf[static_cast<size_t>(i) * 2 + 1] = r;
  }
}

void verify_media_file(const std::string& path, int expected_w, int expected_h) {
  expect(std::filesystem::exists(path), "Output file exists: " + path);
  if (!std::filesystem::exists(path)) return;
  const auto fsize = std::filesystem::file_size(path);
  expect(fsize > 1024, "Output file has positive size (" + std::to_string(fsize) + "): " + path);

  AVFormatContext* fmt = nullptr;
  const int open_ret = avformat_open_input(&fmt, path.c_str(), nullptr, nullptr);
  expect(open_ret >= 0 && fmt != nullptr, "avformat_open_input succeeds for " + path);
  if (open_ret < 0 || !fmt) return;

  const int info_ret = avformat_find_stream_info(fmt, nullptr);
  expect(info_ret >= 0, "avformat_find_stream_info succeeds for " + path);

  int video_streams = 0;
  int audio_streams = 0;
  int vw = 0;
  int vh = 0;
  for (unsigned int i = 0; i < fmt->nb_streams; ++i) {
    const AVCodecParameters* par = fmt->streams[i]->codecpar;
    if (par->codec_type == AVMEDIA_TYPE_VIDEO) {
      ++video_streams;
      vw = par->width;
      vh = par->height;
    } else if (par->codec_type == AVMEDIA_TYPE_AUDIO) {
      ++audio_streams;
    }
  }
  avformat_close_input(&fmt);

  expect(video_streams == 1, "Exactly 1 video stream in " + path);
  expect(audio_streams == 1, "Exactly 1 audio stream in " + path);
  expect(vw == expected_w && vh == expected_h,
         "Expected " + std::to_string(expected_w) + "x" + std::to_string(expected_h) +
             ", got " + std::to_string(vw) + "x" + std::to_string(vh) + " in " + path);
}

void test_format_recording(const std::string& format, const std::string& path, bool use_bgra,
                           int audio_rate) {
  std::remove(path.c_str());

  const int src_w = 640;
  const int src_h = 360;
  // Centered 9:16 crop inside 640x360 -> 202x360 (even dimensions).
  const int crop_w = 202;
  const int crop_h = 360;
  const int crop_x = (src_w - crop_w) / 2;
  const int crop_y = 0;

  VideoFileRecorder rec;
  RecordConfig cfg;
  cfg.output_path = path;
  cfg.format = format;
  cfg.width = crop_w;
  cfg.height = crop_h;
  cfg.fps = 30;
  cfg.video_bitrate_bps = 1'500'000;
  cfg.audio_sample_rate = 48000;

  expect(rec.start(cfg), "VideoFileRecorder::start succeeds for " + format);
  expect(rec.state() == VideoFileRecorder::State::Recording, "State is Recording for " + format);

  std::vector<uint8_t> frame;
  std::vector<float> audio;
  int audio_offset = 0;
  for (int i = 0; i < 20; ++i) {
    fill_test_frame(frame, src_w, src_h, i, use_bgra);
    const int64_t pts_us = static_cast<int64_t>(i) * 33'333LL;
    rec.push_frame(frame.data(), frame.size(), src_w, src_h, crop_x, crop_y, crop_w, crop_h,
                   pts_us, use_bgra);
    fill_sine_stereo(audio, audio_rate / 30, audio_rate, audio_offset);
    audio_offset += audio_rate / 30;
    rec.push_audio_pcm(audio.data(), audio.size(), audio_rate);
    std::this_thread::sleep_for(std::chrono::milliseconds(5));
  }

  rec.stop_and_wait();
  expect(rec.state() == VideoFileRecorder::State::Idle, "State returns to Idle for " + format);

  RecordResult res;
  expect(rec.take_finished_result(res), "take_finished_result returns true for " + format);
  expect(res.ok, "Recording result ok for " + format + " (err=" + res.error + ")");
  expect(rec.encoded_frames() >= 1, "Encoded at least 1 frame for " + format);

  verify_media_file(path, crop_w, crop_h);
  std::remove(path.c_str());
}

} // namespace

int main() {
  expect(VideoFileRecorder::is_format_supported("mp4"), "MP4 format supported");
  expect(VideoFileRecorder::is_format_supported("webm"), "WebM format supported");

  test_format_recording("mp4", "/tmp/test_playhouse_rec.mp4", false, 48000);
  test_format_recording("webm", "/tmp/test_playhouse_rec.webm", true, 44100);

  if (g_failures > 0) {
    std::cerr << g_failures << " recorder test(s) FAILED.\n";
    return 1;
  }
  std::cout << "All recorder tests PASSED.\n";
  return 0;
}
