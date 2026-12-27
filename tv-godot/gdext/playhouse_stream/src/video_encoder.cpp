#include "video_encoder.hpp"

#include <algorithm>
#include <array>
#include <cstring>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
}

namespace playhouse::stream {

namespace {

constexpr std::array<const char*, 4> kEncoderProbeOrder = {
    "h264_nvenc",
    "h264_vaapi",
    "h264_qsv",
    "libx264",
};

void configure_encoder_options(AVCodecContext* ctx, const char* name) {
  if (!ctx || !ctx->priv_data || !name) return;
  const std::string enc(name);
  if (enc == "h264_nvenc") {
    av_opt_set(ctx->priv_data, "profile", "baseline", 0);
    av_opt_set(ctx->priv_data, "preset", "p1", 0);
    av_opt_set(ctx->priv_data, "tune", "ll", 0);
    av_opt_set(ctx->priv_data, "rc", "cbr", 0);
    av_opt_set(ctx->priv_data, "zerolatency", "1", 0);
    av_opt_set(ctx->priv_data, "delay", "0", 0);
    av_opt_set(ctx->priv_data, "no-scenecut", "1", 0);
    av_opt_set(ctx->priv_data, "bf", "0", 0);
    av_opt_set(ctx->priv_data, "forced-idr", "1", 0);
    av_opt_set(ctx->priv_data, "repeat-headers", "1", 0);
    av_opt_set(ctx->priv_data, "intra-refresh", "0", 0);
  } else if (enc == "h264_qsv") {
    av_opt_set(ctx->priv_data, "preset", "veryfast", 0);
    av_opt_set(ctx->priv_data, "look_ahead", "0", 0);
    av_opt_set(ctx->priv_data, "bf", "0", 0);
  } else if (enc == "libx264") {
    av_opt_set(ctx->priv_data, "profile", "baseline", 0);
    av_opt_set(ctx->priv_data, "preset", "ultrafast", 0);
    av_opt_set(ctx->priv_data, "tune", "zerolatency", 0);
    av_opt_set(ctx->priv_data, "x264-params", "bframes=0:scenecut=0:repeat-headers=1", 0);
  }
}

bool is_even(int v) { return (v & 1) == 0; }

int make_even(int v) {
  if (v < 64) return 64;
  return is_even(v) ? v : (v - 1);
}

} // namespace

VideoEncoder::~VideoEncoder() {
  stop();
  close_sync();
}

bool VideoEncoder::start(const std::string& preset, VideoPacketCallback on_packet) {
  stop();
  on_packet_ = std::move(on_packet);
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    const std::string norm = normalize_quality_preset(preset);
    requested_preset_ = norm.empty() ? "1080p60" : norm;
    auto_high_ = (requested_preset_ == "1080p60");
    reconfig_pending_ = false;
    good_feedback_ticks_ = 0;
    bad_feedback_ticks_ = 0;
  }

  QualityPresetSpec spec;
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    spec = get_quality_preset_spec(requested_preset_, auto_high_);
  }

  if (!open_codec(spec)) {
    return false;
  }

  encoded_frames_.store(0);
  frame_counter_ = 0;
  ring_.clear();
  ring_.request_next_idr();

  stop_requested_.store(false);
  running_.store(true);
  worker_ = std::thread(&VideoEncoder::worker_loop, this);
  return true;
}

void VideoEncoder::stop() {
  if (running_.load()) {
    stop_requested_.store(true);
    wake_cv_.notify_all();
    if (worker_.joinable()) worker_.join();
    running_.store(false);
  }
  close_codec();
  ring_.clear();
}

void VideoEncoder::push_rgba(const uint8_t* rgba, size_t byte_count, int width, int height,
                             int64_t pts_us, bool is_bgra) {
  if (!running_.load()) return;
  ring_.push(rgba, byte_count, width, height, pts_us, false, is_bgra);
  wake_cv_.notify_one();
}

void VideoEncoder::set_quality_preset(const std::string& preset) {
  const std::string norm = normalize_quality_preset(preset);
  if (norm.empty()) return;
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (requested_preset_ == norm) return;
  requested_preset_ = norm;
  if (norm == "1080p60") auto_high_ = true;
  if (norm == "720p60") auto_high_ = false;
  reconfig_pending_ = true;
  ring_.request_next_idr();
  wake_cv_.notify_one();
}

void VideoEncoder::request_keyframe() {
  ring_.request_next_idr();
  wake_cv_.notify_one();
}

void VideoEncoder::report_network_feedback(int rtt_ms, double packet_loss_pct) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (requested_preset_ != "auto") return;

  const bool congested = (rtt_ms > 40) || (packet_loss_pct > 1.5);
  const bool healthy = (rtt_ms >= 0 && rtt_ms < 20) && (packet_loss_pct < 0.25);

  if (congested) {
    good_feedback_ticks_ = 0;
    ++bad_feedback_ticks_;
    if (auto_high_ && bad_feedback_ticks_ >= 2) {
      auto_high_ = false;
      bad_feedback_ticks_ = 0;
      reconfig_pending_ = true;
      ring_.request_next_idr();
    }
  } else if (healthy) {
    bad_feedback_ticks_ = 0;
    ++good_feedback_ticks_;
    if (!auto_high_ && good_feedback_ticks_ >= 5) {
      auto_high_ = true;
      good_feedback_ticks_ = 0;
      reconfig_pending_ = true;
      ring_.request_next_idr();
    }
  }
}

std::string VideoEncoder::encoder_name() const {
  std::lock_guard<std::mutex> lock(state_mutex_);
  return encoder_name_;
}

std::string VideoEncoder::active_preset() const {
  std::lock_guard<std::mutex> lock(state_mutex_);
  return requested_preset_;
}

bool VideoEncoder::open_sync(const std::string& preset, int force_width, int force_height) {
  close_sync();
  const std::string norm = normalize_quality_preset(preset);
  QualityPresetSpec spec = get_quality_preset_spec(norm.empty() ? "720p60" : norm, false);
  if (force_width > 0 && force_height > 0) {
    spec.width = make_even(force_width);
    spec.height = make_even(force_height);
  }
  return open_codec(spec);
}

bool VideoEncoder::encode_rgba_sync(const uint8_t* rgba, size_t byte_count, int width, int height,
                                    int64_t pts_us, bool force_idr,
                                    std::vector<EncodedVideoUnit>& out_units) {
  out_units.clear();
  if (!ctx_ || !rgba || byte_count < static_cast<size_t>(width) * static_cast<size_t>(height) * 4) {
    return false;
  }
  FrameSlot slot;
  slot.rgba.assign(rgba, rgba + byte_count);
  slot.width = width;
  slot.height = height;
  slot.pts_us = pts_us;
  slot.force_idr = force_idr;
  return encode_frame_internal(slot, out_units);
}

void VideoEncoder::close_sync() {
  close_codec();
}

void VideoEncoder::worker_loop() {
  std::vector<EncodedVideoUnit> units;
  units.reserve(4);

  while (!stop_requested_.load()) {
    {
      std::unique_lock<std::mutex> lock(wake_mutex_);
      wake_cv_.wait_for(lock, std::chrono::milliseconds(16), [&] {
        return stop_requested_.load() || ring_.pending_count() > 0;
      });
    }
    if (stop_requested_.load()) break;

    bool need_reconfig = false;
    QualityPresetSpec next_spec;
    {
      std::lock_guard<std::mutex> lock(state_mutex_);
      if (reconfig_pending_) {
        need_reconfig = true;
        reconfig_pending_ = false;
        next_spec = get_quality_preset_spec(requested_preset_, auto_high_);
      }
    }
    if (need_reconfig) {
      close_codec();
      if (!open_codec(next_spec)) {
        continue;
      }
      ring_.request_next_idr();
    }

    auto slot = ring_.pop(true);
    if (!slot.has_value()) continue;
    if (need_reconfig) {
      slot->force_idr = true;
    }

    units.clear();
    if (encode_frame_internal(*slot, units) && on_packet_) {
      for (const auto& u : units) {
        on_packet_(u);
      }
    }
  }
}

bool VideoEncoder::open_codec(const QualityPresetSpec& spec) {
  for (const char* name : kEncoderProbeOrder) {
    if (try_open_encoder_by_name(name, spec)) {
      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        encoder_name_ = name;
      }
      active_width_.store(spec.width);
      active_height_.store(spec.height);
      active_fps_.store(spec.fps);
      active_bitrate_bps_.store(spec.bitrate_bps);
      return true;
    }
  }
  return false;
}

bool VideoEncoder::try_open_encoder_by_name(const char* name, const QualityPresetSpec& spec) {
  const AVCodec* codec = avcodec_find_encoder_by_name(name);
  if (!codec) return false;

  AVCodecContext* ctx = avcodec_alloc_context3(codec);
  if (!ctx) return false;

  const std::string enc_str(name);
  const bool is_vaapi = (enc_str == "h264_vaapi");
  const bool use_nv12 = (enc_str == "h264_nvenc" || enc_str == "h264_qsv" || is_vaapi);

  ctx->width = make_even(spec.width);
  ctx->height = make_even(spec.height);
  ctx->time_base = AVRational{1, spec.fps};
  ctx->framerate = AVRational{spec.fps, 1};
  ctx->bit_rate = spec.bitrate_bps;
  ctx->rc_max_rate = spec.bitrate_bps;
  ctx->rc_buffer_size = spec.bitrate_bps / 2;
  ctx->gop_size = spec.fps * 2;
  ctx->max_b_frames = 0;
  ctx->flags &= ~AV_CODEC_FLAG_GLOBAL_HEADER;
  ctx->pix_fmt = is_vaapi ? AV_PIX_FMT_VAAPI : (use_nv12 ? AV_PIX_FMT_NV12 : AV_PIX_FMT_YUV420P);

  configure_encoder_options(ctx, name);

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
  AVPacket* pkt = av_packet_alloc();
  if (!sw_frame || !pkt) {
    if (sw_frame) av_frame_free(&sw_frame);
    if (pkt) av_packet_free(&pkt);
    if (vaapi_dev) av_buffer_unref(&vaapi_dev);
    avcodec_free_context(&ctx);
    return false;
  }

  sw_frame->format = is_vaapi ? AV_PIX_FMT_NV12 : ctx->pix_fmt;
  sw_frame->width = ctx->width;
  sw_frame->height = ctx->height;
  if (av_frame_get_buffer(sw_frame, 32) < 0) {
    av_frame_free(&sw_frame);
    av_packet_free(&pkt);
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
      av_packet_free(&pkt);
      av_buffer_unref(&vaapi_dev);
      avcodec_free_context(&ctx);
      return false;
    }
  }

  ctx_ = ctx;
  vaapi_device_ = vaapi_dev;
  sw_frame_ = sw_frame;
  hw_frame_ = hw_frame;
  pkt_ = pkt;
  return true;
}

void VideoEncoder::close_codec() {
  if (sws_) {
    sws_freeContext(sws_);
    sws_ = nullptr;
  }
  sws_src_w_ = sws_src_h_ = sws_dst_w_ = sws_dst_h_ = 0;
  sws_src_fmt_ = sws_dst_fmt_ = -1;

  if (pkt_) av_packet_free(&pkt_);
  if (hw_frame_) av_frame_free(&hw_frame_);
  if (sw_frame_) av_frame_free(&sw_frame_);
  if (ctx_) avcodec_free_context(&ctx_);
  if (vaapi_device_) av_buffer_unref(&vaapi_device_);
}

bool VideoEncoder::ensure_scaler(int src_w, int src_h, int src_pix_fmt,
                                 int dst_w, int dst_h, int dst_pix_fmt) {
  if (sws_ && sws_src_w_ == src_w && sws_src_h_ == src_h && sws_src_fmt_ == src_pix_fmt &&
      sws_dst_w_ == dst_w && sws_dst_h_ == dst_h && sws_dst_fmt_ == dst_pix_fmt) {
    return true;
  }
  if (sws_) {
    sws_freeContext(sws_);
    sws_ = nullptr;
  }
  sws_ = sws_getContext(src_w, src_h, static_cast<AVPixelFormat>(src_pix_fmt), dst_w, dst_h,
                        static_cast<AVPixelFormat>(dst_pix_fmt), SWS_FAST_BILINEAR,
                        nullptr, nullptr, nullptr);
  if (!sws_) return false;
  sws_src_w_ = src_w;
  sws_src_h_ = src_h;
  sws_src_fmt_ = src_pix_fmt;
  sws_dst_w_ = dst_w;
  sws_dst_h_ = dst_h;
  sws_dst_fmt_ = dst_pix_fmt;
  return true;
}

bool VideoEncoder::encode_frame_internal(const FrameSlot& slot,
                                         std::vector<EncodedVideoUnit>& out_units) {
  if (!ctx_ || !sw_frame_ || !pkt_) return false;
  const size_t min_bytes = static_cast<size_t>(slot.width) * static_cast<size_t>(slot.height) * 4;
  if (slot.rgba.size() < min_bytes) return false;

  const int src_pix_fmt = slot.is_bgra ? AV_PIX_FMT_BGRA : AV_PIX_FMT_RGBA;
  if (!ensure_scaler(slot.width, slot.height, src_pix_fmt, sw_frame_->width, sw_frame_->height,
                     sw_frame_->format)) {
    return false;
  }
  if (av_frame_make_writable(sw_frame_) < 0) return false;

  const uint8_t* src_slices[1] = {slot.rgba.data()};
  const int src_strides[1] = {slot.width * 4};
  sws_scale(sws_, src_slices, src_strides, 0, slot.height, sw_frame_->data, sw_frame_->linesize);

  AVFrame* submit_frame = sw_frame_;
  if (hw_frame_) {
    if (av_hwframe_transfer_data(hw_frame_, sw_frame_, 0) < 0) return false;
    submit_frame = hw_frame_;
  }

  submit_frame->pts = frame_counter_++;
  if (slot.force_idr) {
    submit_frame->pict_type = AV_PICTURE_TYPE_I;
#ifdef AV_FRAME_FLAG_KEY
    submit_frame->flags |= AV_FRAME_FLAG_KEY;
#else
    submit_frame->key_frame = 1;
#endif
  } else {
    submit_frame->pict_type = AV_PICTURE_TYPE_NONE;
#ifdef AV_FRAME_FLAG_KEY
    submit_frame->flags &= ~AV_FRAME_FLAG_KEY;
#else
    submit_frame->key_frame = 0;
#endif
  }

  if (avcodec_send_frame(ctx_, submit_frame) < 0) return false;
  drain_packets(out_units);
  encoded_frames_.fetch_add(1);
  return true;
}

void VideoEncoder::drain_packets(std::vector<EncodedVideoUnit>& out_units) {
  while (true) {
    const int ret = avcodec_receive_packet(ctx_, pkt_);
    if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF || ret < 0) {
      break;
    }
    if (pkt_->size > 0 && pkt_->data) {
      EncodedVideoUnit unit;
      unit.annex_b.assign(pkt_->data, pkt_->data + pkt_->size);
      unit.pts_us = (pkt_->pts * 1'000'000LL) / std::max(1, ctx_->framerate.num);
      unit.is_keyframe = (pkt_->flags & AV_PKT_FLAG_KEY) != 0;
      unit.width = ctx_->width;
      unit.height = ctx_->height;
      out_units.push_back(std::move(unit));
    }
    av_packet_unref(pkt_);
  }
}

} // namespace playhouse::stream
