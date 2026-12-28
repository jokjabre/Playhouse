#pragma once

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

struct AVAudioFifo;
struct AVBufferRef;
struct AVCodecContext;
struct AVFormatContext;
struct AVFrame;
struct AVPacket;
struct AVStream;
struct SwrContext;
struct SwsContext;

namespace playhouse::stream {

struct RecordConfig {
  std::string output_path;
  std::string format = "mp4"; // "mp4" or "webm"
  int width = 1280;
  int height = 720;
  int fps = 60;
  int video_bitrate_bps = 0; // 0 = auto default (12M mp4 / 8M webm)
  int audio_sample_rate = 48000;
  int audio_bitrate_bps = 0; // 0 = auto default (160k aac / 128k opus)
};

struct RecordResult {
  bool ok = false;
  std::string output_path;
  std::string error;
};

struct RecordStats {
  std::string state = "idle";
  std::string format;
  std::string encoder_name;
  std::string output_path;
  double elapsed_sec = 0.0;
  int width = 0;
  int height = 0;
  int fps = 0;
  uint64_t encoded_frames = 0;
  uint64_t dropped_frames = 0;
};

class VideoFileRecorder {
 public:
  enum class State {
    Idle,
    Recording,
    Finalizing,
  };

  VideoFileRecorder() = default;
  ~VideoFileRecorder();

  VideoFileRecorder(const VideoFileRecorder&) = delete;
  VideoFileRecorder& operator=(const VideoFileRecorder&) = delete;

  static bool is_format_supported(const std::string& format);
  static std::string normalize_format(const std::string& format);

  bool start(const RecordConfig& cfg);
  void stop_async();
  void stop_and_wait();

  void push_frame(const uint8_t* pixels, size_t byte_count, int src_w, int src_h,
                  int crop_x, int crop_y, int crop_w, int crop_h,
                  int64_t pts_us, bool is_bgra);
  void push_audio_pcm(const float* stereo_f32, size_t float_count, int sample_rate);

  bool take_finished_result(RecordResult& out);

  State state() const { return state_.load(); }
  std::string state_string() const;
  double elapsed_sec() const;
  RecordStats stats() const;
  std::string encoder_name() const;
  uint64_t encoded_frames() const { return encoded_frames_.load(); }
  uint64_t dropped_frames() const { return dropped_frames_.load(); }

 private:
  struct PendingFrame {
    std::vector<uint8_t> pixels;
    int src_w = 0;
    int src_h = 0;
    int crop_x = 0;
    int crop_y = 0;
    int crop_w = 0;
    int crop_h = 0;
    int64_t pts_us = 0;
    bool is_bgra = false;
  };

  struct PendingAudio {
    std::vector<float> samples;
    int sample_rate = 48000;
  };

  static constexpr size_t kMaxPendingFrames = 4;
  static constexpr size_t kMaxPendingAudioFloats = 48000 * 2 * 2; // 2 seconds stereo

  bool open_container_and_codecs(const RecordConfig& cfg);
  bool open_video_stream(const RecordConfig& cfg, bool use_global_header);
  bool try_open_video_encoder(const char* name, const RecordConfig& cfg, bool use_global_header);
  bool open_audio_stream(const RecordConfig& cfg, bool use_global_header);
  bool try_open_audio_encoder(const char* name, const RecordConfig& cfg, bool use_global_header);
  void close_all_ffmpeg();

  void worker_loop();
  void process_video_frame(const PendingFrame& frame);
  void process_audio_chunk(const PendingAudio& chunk);
  void flush_audio_fifo(bool drain_partial);
  void flush_encoders_and_trailer();

  bool ensure_video_scaler(int crop_w, int crop_h, int src_pix_fmt,
                           int dst_w, int dst_h, int dst_pix_fmt);
  bool ensure_audio_resampler(int src_rate);
  void drain_codec_packets(AVCodecContext* ctx, AVStream* stream);
  void finalize_error(const std::string& message);

  std::atomic<State> state_{State::Idle};
  std::atomic<bool> stop_requested_{false};
  std::atomic<uint64_t> encoded_frames_{0};
  std::atomic<uint64_t> dropped_frames_{0};
  std::atomic<int64_t> start_wall_us_{0};
  std::atomic<int64_t> final_elapsed_us_{0};

  mutable std::mutex mutex_;
  std::condition_variable cv_;
  std::deque<PendingFrame> video_queue_;
  std::deque<PendingAudio> audio_queue_;
  size_t queued_audio_floats_ = 0;

  bool has_finished_result_ = false;
  RecordResult finished_result_;

  std::string format_;
  std::string output_path_;
  std::string encoder_name_;
  int width_ = 0;
  int height_ = 0;
  int fps_ = 60;

  std::thread worker_;

  // Worker-only FFmpeg state (accessed exclusively by worker_ while running,
  // or on calling thread during open/close when worker_ is not running).
  AVFormatContext* fmt_ctx_ = nullptr;
  AVStream* video_stream_ = nullptr;
  AVCodecContext* video_ctx_ = nullptr;
  AVBufferRef* vaapi_device_ = nullptr;
  AVFrame* video_sw_frame_ = nullptr;
  AVFrame* video_hw_frame_ = nullptr;
  SwsContext* sws_ = nullptr;
  int sws_src_w_ = 0;
  int sws_src_h_ = 0;
  int sws_src_fmt_ = -1;
  int sws_dst_w_ = 0;
  int sws_dst_h_ = 0;
  int sws_dst_fmt_ = -1;

  AVStream* audio_stream_ = nullptr;
  AVCodecContext* audio_ctx_ = nullptr;
  SwrContext* swr_ = nullptr;
  int swr_src_rate_ = 0;
  AVAudioFifo* audio_fifo_ = nullptr;
  AVFrame* audio_frame_ = nullptr;

  AVPacket* pkt_ = nullptr;

  bool header_written_ = false;
  bool has_first_video_frame_ = false;
  int64_t first_video_pts_us_ = 0;
  int64_t last_video_pts_ = -1;
  int64_t audio_samples_encoded_ = 0;
  std::string worker_error_;
};

} // namespace playhouse::stream
