#include "video_file_recorder.hpp"

#include <algorithm>
#include <array>
#include <chrono>
#include <cstring>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/audio_fifo.h>
#include <libavutil/channel_layout.h>
#include <libavutil/dict.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/mathematics.h>
#include <libavutil/opt.h>
#include <libavutil/samplefmt.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
}

namespace playhouse::stream {

namespace {

constexpr std::array<const char*, 4> kMp4VideoEncoders = {
    "h264_nvenc",
    "h264_vaapi",
    "h264_qsv",
    "libx264",
};

constexpr std::array<const char*, 2> kWebmVideoEncoders = {
    "libvpx",
    "libvpx-vp9",
};

constexpr std::array<const char*, 1> kMp4AudioEncoders = {
    "aac",
};

constexpr std::array<const char*, 2> kWebmAudioEncoders = {
    "libopus",
    "libvorbis",
};

int64_t now_steady_us() {
  using namespace std::chrono;
  return duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count();
}

int make_even_dim(int v) {
  if (v < 64) return 64;
  return (v & 1) == 0 ? v : (v - 1);
}

std::string av_err_str(int errnum) {
  char buf[AV_ERROR_MAX_STRING_SIZE] = {};
  av_strerror(errnum, buf, sizeof(buf));
  return std::string(buf);
}

bool codec_supports_sample_fmt(const AVCodec* codec, AVSampleFormat fmt) {
  if (!codec || !codec->sample_fmts) return true;
  for (const AVSampleFormat* p = codec->sample_fmts; *p != AV_SAMPLE_FMT_NONE; ++p) {
    if (*p == fmt) return true;
  }
  return false;
}

AVSampleFormat pick_sample_fmt(const AVCodec* codec, AVSampleFormat preferred) {
  if (codec_supports_sample_fmt(codec, preferred)) return preferred;
  if (codec && codec->sample_fmts && codec->sample_fmts[0] != AV_SAMPLE_FMT_NONE) {
    return codec->sample_fmts[0];
  }
  return preferred;
}

void configure_file_video_options(AVCodecContext* ctx, const char* name) {
  if (!ctx || !ctx->priv_data || !name) return;
  const std::string enc(name);
  if (enc == "h264_nvenc") {
    av_opt_set(ctx->priv_data, "preset", "p4", 0);
    av_opt_set(ctx->priv_data, "tune", "hq", 0);
    av_opt_set(ctx->priv_data, "rc", "vbr", 0);
    av_opt_set(ctx->priv_data, "bf", "0", 0);
  } else if (enc == "h264_qsv") {
    av_opt_set(ctx->priv_data, "preset", "veryfast", 0);
    av_opt_set(ctx->priv_data, "bf", "0", 0);
  } else if (enc == "libx264") {
    av_opt_set(ctx->priv_data, "preset", "veryfast", 0);
    av_opt_set(ctx->priv_data, "tune", "zerolatency", 0);
    av_opt_set(ctx->priv_data, "crf", "20", 0);
  } else if (enc == "libvpx") {
    av_opt_set(ctx->priv_data, "deadline", "realtime", 0);
    av_opt_set(ctx->priv_data, "cpu-used", "6", 0);
    av_opt_set(ctx->priv_data, "auto-alt-ref", "0", 0);
  } else if (enc == "libvpx-vp9") {
    av_opt_set(ctx->priv_data, "deadline", "realtime", 0);
    av_opt_set(ctx->priv_data, "cpu-used", "6", 0);
    av_opt_set(ctx->priv_data, "row-mt", "1", 0);
  }
}

bool any_encoder_exists(const char* const* names, size_t count) {
  for (size_t i = 0; i < count; ++i) {
    if (avcodec_find_encoder_by_name(names[i]) != nullptr) {
      return true;
    }
  }
  return false;
}

} // namespace

VideoFileRecorder::~VideoFileRecorder() {
  stop_and_wait();
}

std::string VideoFileRecorder::normalize_format(const std::string& format) {
  std::string lower;
  lower.reserve(format.size());
  for (char c : format) {
    lower.push_back(static_cast<char>(std::tolower(static_cast<unsigned char>(c))));
  }
  if (lower == "webm") return "webm";
  return "mp4";
}

bool VideoFileRecorder::is_format_supported(const std::string& format) {
  const std::string fmt = normalize_format(format);
  if (fmt == "webm") {
    return any_encoder_exists(kWebmVideoEncoders.data(), kWebmVideoEncoders.size()) &&
           any_encoder_exists(kWebmAudioEncoders.data(), kWebmAudioEncoders.size());
  }
  return any_encoder_exists(kMp4VideoEncoders.data(), kMp4VideoEncoders.size()) &&
         any_encoder_exists(kMp4AudioEncoders.data(), kMp4AudioEncoders.size());
}

bool VideoFileRecorder::start(const RecordConfig& raw_cfg) {
  if (state_.load() != State::Idle) {
    return false;
  }
  if (worker_.joinable()) {
    worker_.join();
  }
  if (raw_cfg.output_path.empty()) {
    return false;
  }

  RecordConfig cfg = raw_cfg;
  cfg.format = normalize_format(cfg.format);
  cfg.width = make_even_dim(cfg.width);
  cfg.height = make_even_dim(cfg.height);
  cfg.fps = std::clamp(cfg.fps, 15, 120);
  if (cfg.video_bitrate_bps <= 0) {
    cfg.video_bitrate_bps = (cfg.format == "webm") ? 8'000'000 : 12'000'000;
  }
  if (cfg.audio_sample_rate <= 0) {
    cfg.audio_sample_rate = 48000;
  }
  if (cfg.audio_bitrate_bps <= 0) {
    cfg.audio_bitrate_bps = (cfg.format == "webm") ? 128'000 : 160'000;
  }

  {
    std::lock_guard<std::mutex> lock(mutex_);
    video_queue_.clear();
    audio_queue_.clear();
    queued_audio_floats_ = 0;
    has_finished_result_ = false;
    finished_result_ = RecordResult{};
    format_ = cfg.format;
    output_path_ = cfg.output_path;
    encoder_name_.clear();
    width_ = cfg.width;
    height_ = cfg.height;
    fps_ = cfg.fps;
  }

  header_written_ = false;
  has_first_video_frame_ = false;
  first_video_pts_us_ = 0;
  last_video_pts_ = -1;
  audio_samples_encoded_ = 0;
  worker_error_.clear();
  encoded_frames_.store(0);
  dropped_frames_.store(0);
  stop_requested_.store(false);

  if (!open_container_and_codecs(cfg)) {
    close_all_ffmpeg();
    return false;
  }

  start_wall_us_.store(now_steady_us());
  final_elapsed_us_.store(0);
  state_.store(State::Recording);
  worker_ = std::thread(&VideoFileRecorder::worker_loop, this);
  return true;
}

void VideoFileRecorder::stop_async() {
  State expected = State::Recording;
  if (!state_.compare_exchange_strong(expected, State::Finalizing)) {
    return;
  }
  final_elapsed_us_.store(std::max<int64_t>(0, now_steady_us() - start_wall_us_.load()));
  stop_requested_.store(true);
  cv_.notify_all();
}

void VideoFileRecorder::stop_and_wait() {
  if (state_.load() == State::Recording) {
    stop_async();
  }
  if (worker_.joinable()) {
    worker_.join();
  }
}

void VideoFileRecorder::push_frame(const uint8_t* pixels, size_t byte_count, int src_w, int src_h,
                                   int crop_x, int crop_y, int crop_w, int crop_h,
                                   int64_t pts_us, bool is_bgra) {
  if (state_.load() != State::Recording) return;
  if (!pixels || src_w <= 0 || src_h <= 0) return;
  const size_t min_bytes = static_cast<size_t>(src_w) * static_cast<size_t>(src_h) * 4;
  if (byte_count < min_bytes) return;

  PendingFrame frame;
  frame.pixels.assign(pixels, pixels + min_bytes);
  frame.src_w = src_w;
  frame.src_h = src_h;
  frame.crop_x = crop_x;
  frame.crop_y = crop_y;
  frame.crop_w = crop_w > 0 ? crop_w : src_w;
  frame.crop_h = crop_h > 0 ? crop_h : src_h;
  frame.pts_us = pts_us;
  frame.is_bgra = is_bgra;

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (video_queue_.size() >= kMaxPendingFrames) {
      video_queue_.pop_front();
      dropped_frames_.fetch_add(1);
    }
    video_queue_.push_back(std::move(frame));
  }
  cv_.notify_one();
}

void VideoFileRecorder::push_audio_pcm(const float* stereo_f32, size_t float_count, int sample_rate) {
  if (state_.load() != State::Recording) return;
  if (!stereo_f32 || float_count < 2 || sample_rate <= 0) return;

  const size_t aligned_count = float_count & ~static_cast<size_t>(1);
  if (aligned_count == 0) return;

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (queued_audio_floats_ + aligned_count > kMaxPendingAudioFloats) {
      return;
    }
    PendingAudio chunk;
    chunk.samples.assign(stereo_f32, stereo_f32 + aligned_count);
    chunk.sample_rate = sample_rate;
    queued_audio_floats_ += aligned_count;
    audio_queue_.push_back(std::move(chunk));
  }
  cv_.notify_one();
}

bool VideoFileRecorder::take_finished_result(RecordResult& out) {
  std::lock_guard<std::mutex> lock(mutex_);
  if (!has_finished_result_) return false;
  out = finished_result_;
  has_finished_result_ = false;
  finished_result_ = RecordResult{};
  return true;
}

std::string VideoFileRecorder::state_string() const {
  switch (state_.load()) {
    case State::Recording:
      return "recording";
    case State::Finalizing:
      return "finalizing";
    case State::Idle:
    default:
      return "idle";
  }
}

double VideoFileRecorder::elapsed_sec() const {
  const State s = state_.load();
  if (s == State::Recording) {
    const int64_t us = std::max<int64_t>(0, now_steady_us() - start_wall_us_.load());
    return static_cast<double>(us) * 1e-6;
  }
  if (s == State::Finalizing) {
    return static_cast<double>(final_elapsed_us_.load()) * 1e-6;
  }
  return 0.0;
}

RecordStats VideoFileRecorder::stats() const {
  RecordStats st;
  st.state = state_string();
  st.elapsed_sec = elapsed_sec();
  st.encoded_frames = encoded_frames_.load();
  st.dropped_frames = dropped_frames_.load();
  {
    std::lock_guard<std::mutex> lock(mutex_);
    st.format = format_;
    st.encoder_name = encoder_name_;
    st.output_path = output_path_;
    st.width = width_;
    st.height = height_;
    st.fps = fps_;
  }
  return st;
}

std::string VideoFileRecorder::encoder_name() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return encoder_name_;
}

bool VideoFileRecorder::open_container_and_codecs(const RecordConfig& cfg) {
  int ret = avformat_alloc_output_context2(
      &fmt_ctx_, nullptr, cfg.format.c_str(), cfg.output_path.c_str());
  if (ret < 0 || !fmt_ctx_) {
    return false;
  }

  pkt_ = av_packet_alloc();
  if (!pkt_) {
    return false;
  }

  const bool use_global_header = (fmt_ctx_->oformat->flags & AVFMT_GLOBALHEADER) != 0;
  if (!open_video_stream(cfg, use_global_header)) {
    return false;
  }
  if (!open_audio_stream(cfg, use_global_header)) {
    return false;
  }

  if ((fmt_ctx_->oformat->flags & AVFMT_NOFILE) == 0) {
    ret = avio_open(&fmt_ctx_->pb, cfg.output_path.c_str(), AVIO_FLAG_WRITE);
    if (ret < 0) {
      return false;
    }
  }

  AVDictionary* mux_opts = nullptr;
  if (cfg.format == "mp4") {
    av_dict_set(&mux_opts, "movflags", "+faststart", 0);
  }
  ret = avformat_write_header(fmt_ctx_, &mux_opts);
  av_dict_free(&mux_opts);
  if (ret < 0) {
    return false;
  }
  header_written_ = true;
  return true;
}

bool VideoFileRecorder::open_video_stream(const RecordConfig& cfg, bool use_global_header) {
  video_stream_ = avformat_new_stream(fmt_ctx_, nullptr);
  if (!video_stream_) return false;
  video_stream_->id = 0;

  bool opened = false;
  if (cfg.format == "webm") {
    for (const char* name : kWebmVideoEncoders) {
      if (try_open_video_encoder(name, cfg, use_global_header)) {
        opened = true;
        break;
      }
    }
  } else {
    for (const char* name : kMp4VideoEncoders) {
      if (try_open_video_encoder(name, cfg, use_global_header)) {
        opened = true;
        break;
      }
    }
  }
  if (!opened || !video_ctx_) return false;

  if (avcodec_parameters_from_context(video_stream_->codecpar, video_ctx_) < 0) {
    return false;
  }
  video_stream_->time_base = video_ctx_->time_base;
  return true;
}

bool VideoFileRecorder::try_open_video_encoder(const char* name, const RecordConfig& cfg,
                                               bool use_global_header) {
  const AVCodec* codec = avcodec_find_encoder_by_name(name);
  if (!codec) return false;

  AVCodecContext* ctx = avcodec_alloc_context3(codec);
  if (!ctx) return false;

  const std::string enc_str(name);
  const bool is_vaapi = (enc_str == "h264_vaapi");
  const bool use_nv12 = (enc_str == "h264_nvenc" || enc_str == "h264_qsv" || is_vaapi);

  ctx->width = cfg.width;
  ctx->height = cfg.height;
  // High-resolution microsecond-like time base allows variable capture intervals cleanly.
  ctx->time_base = AVRational{1, 90000};
  ctx->framerate = AVRational{cfg.fps, 1};
  ctx->bit_rate = cfg.video_bitrate_bps;
  ctx->gop_size = cfg.fps * 2;
  ctx->max_b_frames = 0;
  ctx->pix_fmt = is_vaapi ? AV_PIX_FMT_VAAPI : (use_nv12 ? AV_PIX_FMT_NV12 : AV_PIX_FMT_YUV420P);
  if (use_global_header) {
    ctx->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
  }

  configure_file_video_options(ctx, name);

  AVBufferRef* vaapi_dev = nullptr;
  if (is_vaapi) {
    if (av_hwdevice_ctx_create(&vaapi_dev, AV_HWDEVICE_TYPE_VAAPI, nullptr, nullptr, 0) < 0) {
      avcodec_free_context(&ctx);
      return false;
    }
    AVBufferRef* hw_frames_ref = av_hwframe_ctx_alloc(vaapi_dev);
    if (!hw_frames_ref) {
      av_buffer_unref(&vaapi_dev);
      avcodec_free_context(&ctx);
      return false;
    }
    auto* frames_ctx = reinterpret_cast<AVHWFramesContext*>(hw_frames_ref->data);
    frames_ctx->format = AV_PIX_FMT_VAAPI;
    frames_ctx->sw_format = AV_PIX_FMT_NV12;
    frames_ctx->width = ctx->width;
    frames_ctx->height = ctx->height;
    frames_ctx->initial_pool_size = 8;
    if (av_hwframe_ctx_init(hw_frames_ref) < 0) {
      av_buffer_unref(&hw_frames_ref);
      av_buffer_unref(&vaapi_dev);
      avcodec_free_context(&ctx);
      return false;
    }
    ctx->hw_frames_ctx = av_buffer_ref(hw_frames_ref);
    av_buffer_unref(&hw_frames_ref);
  }

  if (avcodec_open2(ctx, codec, nullptr) < 0) {
    if (vaapi_dev) av_buffer_unref(&vaapi_dev);
    avcodec_free_context(&ctx);
    return false;
  }

  AVFrame* sw_frame = av_frame_alloc();
  if (!sw_frame) {
    if (vaapi_dev) av_buffer_unref(&vaapi_dev);
    avcodec_free_context(&ctx);
    return false;
  }
  sw_frame->format = is_vaapi ? AV_PIX_FMT_NV12 : ctx->pix_fmt;
  sw_frame->width = ctx->width;
  sw_frame->height = ctx->height;
  if (av_frame_get_buffer(sw_frame, 32) < 0) {
    av_frame_free(&sw_frame);
    if (vaapi_dev) av_buffer_unref(&vaapi_dev);
    avcodec_free_context(&ctx);
    return false;
  }

  AVFrame* hw_frame = nullptr;
  if (is_vaapi) {
    hw_frame = av_frame_alloc();
    if (!hw_frame || av_hwframe_get_buffer(ctx->hw_frames_ctx, hw_frame, 0) < 0) {
      if (hw_frame) av_frame_free(&hw_frame);
      av_frame_free(&sw_frame);
      av_buffer_unref(&vaapi_dev);
      avcodec_free_context(&ctx);
      return false;
    }
  }

  video_ctx_ = ctx;
  vaapi_device_ = vaapi_dev;
  video_sw_frame_ = sw_frame;
  video_hw_frame_ = hw_frame;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    encoder_name_ = name;
  }
  return true;
}

bool VideoFileRecorder::open_audio_stream(const RecordConfig& cfg, bool use_global_header) {
  audio_stream_ = avformat_new_stream(fmt_ctx_, nullptr);
  if (!audio_stream_) return false;
  audio_stream_->id = 1;

  bool opened = false;
  if (cfg.format == "webm") {
    for (const char* name : kWebmAudioEncoders) {
      if (try_open_audio_encoder(name, cfg, use_global_header)) {
        opened = true;
        break;
      }
    }
  } else {
    for (const char* name : kMp4AudioEncoders) {
      if (try_open_audio_encoder(name, cfg, use_global_header)) {
        opened = true;
        break;
      }
    }
  }
  if (!opened || !audio_ctx_) return false;

  if (avcodec_parameters_from_context(audio_stream_->codecpar, audio_ctx_) < 0) {
    return false;
  }
  audio_stream_->time_base = audio_ctx_->time_base;
  return true;
}

bool VideoFileRecorder::try_open_audio_encoder(const char* name, const RecordConfig& cfg,
                                               bool use_global_header) {
  const AVCodec* codec = avcodec_find_encoder_by_name(name);
  if (!codec) return false;

  AVCodecContext* ctx = avcodec_alloc_context3(codec);
  if (!ctx) return false;

  ctx->sample_rate = cfg.audio_sample_rate;
  av_channel_layout_default(&ctx->ch_layout, 2);
  ctx->bit_rate = cfg.audio_bitrate_bps;
  ctx->sample_fmt = pick_sample_fmt(codec, AV_SAMPLE_FMT_FLTP);
  ctx->time_base = AVRational{1, ctx->sample_rate};
  if (use_global_header) {
    ctx->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
  }

  if (avcodec_open2(ctx, codec, nullptr) < 0) {
    avcodec_free_context(&ctx);
    return false;
  }

  const int frame_size = (ctx->frame_size > 0) ? ctx->frame_size : 960;
  AVAudioFifo* fifo = av_audio_fifo_alloc(ctx->sample_fmt, ctx->ch_layout.nb_channels, frame_size * 8);
  AVFrame* frame = av_frame_alloc();
  if (!fifo || !frame) {
    if (fifo) av_audio_fifo_free(fifo);
    if (frame) av_frame_free(&frame);
    avcodec_free_context(&ctx);
    return false;
  }

  frame->nb_samples = frame_size;
  frame->format = ctx->sample_fmt;
  av_channel_layout_copy(&frame->ch_layout, &ctx->ch_layout);
  frame->sample_rate = ctx->sample_rate;
  if (av_frame_get_buffer(frame, 0) < 0) {
    av_audio_fifo_free(fifo);
    av_frame_free(&frame);
    avcodec_free_context(&ctx);
    return false;
  }

  audio_ctx_ = ctx;
  audio_fifo_ = fifo;
  audio_frame_ = frame;
  return true;
}

void VideoFileRecorder::close_all_ffmpeg() {
  if (sws_) {
    sws_freeContext(sws_);
    sws_ = nullptr;
  }
  sws_src_w_ = sws_src_h_ = sws_dst_w_ = sws_dst_h_ = 0;
  sws_src_fmt_ = sws_dst_fmt_ = -1;

  if (swr_) {
    swr_free(&swr_);
  }
  swr_src_rate_ = 0;

  if (audio_fifo_) {
    av_audio_fifo_free(audio_fifo_);
    audio_fifo_ = nullptr;
  }
  if (audio_frame_) {
    av_frame_free(&audio_frame_);
  }
  if (audio_ctx_) {
    avcodec_free_context(&audio_ctx_);
  }

  if (video_hw_frame_) {
    av_frame_free(&video_hw_frame_);
  }
  if (video_sw_frame_) {
    av_frame_free(&video_sw_frame_);
  }
  if (video_ctx_) {
    avcodec_free_context(&video_ctx_);
  }
  if (vaapi_device_) {
    av_buffer_unref(&vaapi_device_);
  }

  if (pkt_) {
    av_packet_free(&pkt_);
  }

  if (fmt_ctx_) {
    if ((fmt_ctx_->oformat->flags & AVFMT_NOFILE) == 0 && fmt_ctx_->pb) {
      avio_closep(&fmt_ctx_->pb);
    }
    avformat_free_context(fmt_ctx_);
    fmt_ctx_ = nullptr;
  }
  video_stream_ = nullptr;
  audio_stream_ = nullptr;
}

void VideoFileRecorder::worker_loop() {
  while (true) {
    bool has_video = false;
    bool has_audio = false;
    PendingFrame frame;
    PendingAudio audio;
    bool stopping = false;

    {
      std::unique_lock<std::mutex> lock(mutex_);
      cv_.wait_for(lock, std::chrono::milliseconds(16), [&] {
        return stop_requested_.load() || !video_queue_.empty() || !audio_queue_.empty();
      });
      stopping = stop_requested_.load();
      if (!video_queue_.empty()) {
        frame = std::move(video_queue_.front());
        video_queue_.pop_front();
        has_video = true;
      } else if (!audio_queue_.empty()) {
        audio = std::move(audio_queue_.front());
        audio_queue_.pop_front();
        if (queued_audio_floats_ >= audio.samples.size()) {
          queued_audio_floats_ -= audio.samples.size();
        } else {
          queued_audio_floats_ = 0;
        }
        has_audio = true;
      }
    }

    if (has_video) {
      process_video_frame(frame);
      continue;
    }
    if (has_audio) {
      process_audio_chunk(audio);
      continue;
    }
    if (stopping) {
      break;
    }
  }

  flush_encoders_and_trailer();
  const bool ok = worker_error_.empty() && header_written_;
  const std::string err = worker_error_;
  const std::string out_path = output_path_;

  close_all_ffmpeg();

  {
    std::lock_guard<std::mutex> lock(mutex_);
    video_queue_.clear();
    audio_queue_.clear();
    queued_audio_floats_ = 0;
    finished_result_.ok = ok;
    finished_result_.output_path = out_path;
    finished_result_.error = err;
    has_finished_result_ = true;
  }
  state_.store(State::Idle);
}

bool VideoFileRecorder::ensure_video_scaler(int crop_w, int crop_h, int src_pix_fmt,
                                            int dst_w, int dst_h, int dst_pix_fmt) {
  if (sws_ && sws_src_w_ == crop_w && sws_src_h_ == crop_h && sws_src_fmt_ == src_pix_fmt &&
      sws_dst_w_ == dst_w && sws_dst_h_ == dst_h && sws_dst_fmt_ == dst_pix_fmt) {
    return true;
  }
  if (sws_) {
    sws_freeContext(sws_);
    sws_ = nullptr;
  }
  sws_ = sws_getContext(crop_w, crop_h, static_cast<AVPixelFormat>(src_pix_fmt),
                        dst_w, dst_h, static_cast<AVPixelFormat>(dst_pix_fmt),
                        SWS_BILINEAR, nullptr, nullptr, nullptr);
  if (!sws_) return false;
  sws_src_w_ = crop_w;
  sws_src_h_ = crop_h;
  sws_src_fmt_ = src_pix_fmt;
  sws_dst_w_ = dst_w;
  sws_dst_h_ = dst_h;
  sws_dst_fmt_ = dst_pix_fmt;
  return true;
}

void VideoFileRecorder::process_video_frame(const PendingFrame& frame) {
  if (!video_ctx_ || !video_sw_frame_ || !video_stream_) return;

  const int cx = std::clamp(frame.crop_x, 0, frame.src_w - 1);
  const int cy = std::clamp(frame.crop_y, 0, frame.src_h - 1);
  const int cw = std::clamp(frame.crop_w, 1, frame.src_w - cx);
  const int ch = std::clamp(frame.crop_h, 1, frame.src_h - cy);
  const int src_pix_fmt = frame.is_bgra ? AV_PIX_FMT_BGRA : AV_PIX_FMT_RGBA;

  if (!ensure_video_scaler(cw, ch, src_pix_fmt,
                           video_sw_frame_->width, video_sw_frame_->height,
                           video_sw_frame_->format)) {
    finalize_error("Failed to create video scaler");
    return;
  }

  if (av_frame_make_writable(video_sw_frame_) < 0) return;

  const size_t offset = (static_cast<size_t>(cy) * static_cast<size_t>(frame.src_w) +
                         static_cast<size_t>(cx)) * 4;
  const uint8_t* src_slices[1] = {frame.pixels.data() + offset};
  const int src_strides[1] = {frame.src_w * 4};
  sws_scale(sws_, src_slices, src_strides, 0, ch,
            video_sw_frame_->data, video_sw_frame_->linesize);

  AVFrame* submit = video_sw_frame_;
  if (video_hw_frame_) {
    if (av_hwframe_transfer_data(video_hw_frame_, video_sw_frame_, 0) < 0) {
      finalize_error("Failed to upload video frame to VAAPI");
      return;
    }
    submit = video_hw_frame_;
  }

  if (!has_first_video_frame_) {
    has_first_video_frame_ = true;
    first_video_pts_us_ = frame.pts_us;
  }
  const int64_t rel_us = std::max<int64_t>(0, frame.pts_us - first_video_pts_us_);
  int64_t pts = av_rescale_q(rel_us, AVRational{1, 1000000}, video_ctx_->time_base);
  if (pts <= last_video_pts_) {
    pts = last_video_pts_ + 1;
  }
  last_video_pts_ = pts;
  submit->pts = pts;
  submit->pict_type = AV_PICTURE_TYPE_NONE;

  const int send_ret = avcodec_send_frame(video_ctx_, submit);
  if (send_ret < 0 && send_ret != AVERROR(EAGAIN)) {
    finalize_error("Video encode error: " + av_err_str(send_ret));
    return;
  }
  drain_codec_packets(video_ctx_, video_stream_);
  encoded_frames_.fetch_add(1);
}

bool VideoFileRecorder::ensure_audio_resampler(int src_rate) {
  if (!audio_ctx_) return false;
  if (swr_ && swr_src_rate_ == src_rate) return true;
  if (swr_) {
    swr_free(&swr_);
  }
  AVChannelLayout in_layout;
  av_channel_layout_default(&in_layout, 2);
  const int ret = swr_alloc_set_opts2(
      &swr_,
      &audio_ctx_->ch_layout, audio_ctx_->sample_fmt, audio_ctx_->sample_rate,
      &in_layout, AV_SAMPLE_FMT_FLT, src_rate,
      0, nullptr);
  av_channel_layout_uninit(&in_layout);
  if (ret < 0 || !swr_) {
    swr_ = nullptr;
    return false;
  }
  if (swr_init(swr_) < 0) {
    swr_free(&swr_);
    return false;
  }
  swr_src_rate_ = src_rate;
  return true;
}

void VideoFileRecorder::process_audio_chunk(const PendingAudio& chunk) {
  if (!audio_ctx_ || !audio_fifo_ || !audio_stream_) return;
  // Drop audio captured before the first video frame so A/V start aligned at t=0.
  if (!has_first_video_frame_) return;
  if (!ensure_audio_resampler(chunk.sample_rate)) return;

  const int in_samples = static_cast<int>(chunk.samples.size() / 2);
  if (in_samples <= 0) return;

  const int out_capacity = std::max(
      1,
      static_cast<int>(av_rescale_rnd(
          swr_get_delay(swr_, chunk.sample_rate) + in_samples,
          audio_ctx_->sample_rate, chunk.sample_rate, AV_ROUND_UP)));

  uint8_t** converted = nullptr;
  int linesize = 0;
  if (av_samples_alloc_array_and_samples(
          &converted, &linesize, audio_ctx_->ch_layout.nb_channels,
          out_capacity, audio_ctx_->sample_fmt, 0) < 0) {
    return;
  }

  const uint8_t* in_ptrs[1] = {reinterpret_cast<const uint8_t*>(chunk.samples.data())};
  const int converted_samples = swr_convert(swr_, converted, out_capacity, in_ptrs, in_samples);
  if (converted_samples > 0) {
    av_audio_fifo_write(audio_fifo_, reinterpret_cast<void**>(converted), converted_samples);
  }
  if (converted) {
    av_freep(&converted[0]);
    av_freep(&converted);
  }

  flush_audio_fifo(false);
}

void VideoFileRecorder::flush_audio_fifo(bool drain_partial) {
  if (!audio_ctx_ || !audio_fifo_ || !audio_frame_ || !audio_stream_) return;
  const int frame_size = (audio_ctx_->frame_size > 0) ? audio_ctx_->frame_size : 960;

  while (true) {
    const int avail = av_audio_fifo_size(audio_fifo_);
    if (avail <= 0) break;
    if (!drain_partial && avail < frame_size) break;

    const int to_read = std::min(avail, frame_size);
    if (av_frame_make_writable(audio_frame_) < 0) break;

    const int read_samples = av_audio_fifo_read(
        audio_fifo_, reinterpret_cast<void**>(audio_frame_->data), to_read);
    if (read_samples <= 0) break;

    if (read_samples < frame_size) {
      av_samples_set_silence(
          audio_frame_->data, read_samples, frame_size - read_samples,
          audio_ctx_->ch_layout.nb_channels, audio_ctx_->sample_fmt);
    }

    audio_frame_->nb_samples = (drain_partial &&
                                (audio_ctx_->codec->capabilities & AV_CODEC_CAP_VARIABLE_FRAME_SIZE))
                                   ? read_samples
                                   : frame_size;
    audio_frame_->pts = audio_samples_encoded_;
    audio_samples_encoded_ += audio_frame_->nb_samples;

    const int ret = avcodec_send_frame(audio_ctx_, audio_frame_);
    if (ret < 0 && ret != AVERROR(EAGAIN)) {
      finalize_error("Audio encode error: " + av_err_str(ret));
      break;
    }
    drain_codec_packets(audio_ctx_, audio_stream_);
  }
}

void VideoFileRecorder::flush_encoders_and_trailer() {
  if (!fmt_ctx_ || !header_written_) return;

  if (video_ctx_ && video_stream_) {
    avcodec_send_frame(video_ctx_, nullptr);
    drain_codec_packets(video_ctx_, video_stream_);
  }

  if (audio_ctx_ && audio_stream_) {
    flush_audio_fifo(true);
    avcodec_send_frame(audio_ctx_, nullptr);
    drain_codec_packets(audio_ctx_, audio_stream_);
  }

  const int trailer_ret = av_write_trailer(fmt_ctx_);
  if (trailer_ret < 0 && worker_error_.empty()) {
    finalize_error("Failed to write trailer: " + av_err_str(trailer_ret));
  }
}

void VideoFileRecorder::drain_codec_packets(AVCodecContext* ctx, AVStream* stream) {
  if (!ctx || !stream || !fmt_ctx_ || !pkt_) return;
  while (true) {
    const int ret = avcodec_receive_packet(ctx, pkt_);
    if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF || ret < 0) {
      break;
    }
    av_packet_rescale_ts(pkt_, ctx->time_base, stream->time_base);
    pkt_->stream_index = stream->index;
    const int write_ret = av_interleaved_write_frame(fmt_ctx_, pkt_);
    av_packet_unref(pkt_);
    if (write_ret < 0 && worker_error_.empty()) {
      finalize_error("Mux error: " + av_err_str(write_ret));
      break;
    }
  }
}

void VideoFileRecorder::finalize_error(const std::string& message) {
  if (worker_error_.empty()) {
    worker_error_ = message;
  }
}

} // namespace playhouse::stream
