#include "playhouse_video_recorder.hpp"

#include <godot_cpp/core/class_db.hpp>

namespace godot {

using namespace playhouse::stream;

PlayhouseVideoRecorder::PlayhouseVideoRecorder() = default;

PlayhouseVideoRecorder::~PlayhouseVideoRecorder() {
  recorder_.stop_and_wait();
}

void PlayhouseVideoRecorder::_bind_methods() {
  ClassDB::bind_static_method("PlayhouseVideoRecorder",
                               D_METHOD("is_format_supported", "format"),
                               &PlayhouseVideoRecorder::is_format_supported);
  ClassDB::bind_method(D_METHOD("start", "config"), &PlayhouseVideoRecorder::start);
  ClassDB::bind_method(D_METHOD("stop_async"), &PlayhouseVideoRecorder::stop_async);
  ClassDB::bind_method(
      D_METHOD("push_rgba_frame", "rgba", "src_w", "src_h", "crop_x", "crop_y", "crop_w", "crop_h", "pts_us"),
      &PlayhouseVideoRecorder::push_rgba_frame);
  ClassDB::bind_method(
      D_METHOD("push_bgra_frame", "bgra", "src_w", "src_h", "crop_x", "crop_y", "crop_w", "crop_h", "pts_us"),
      &PlayhouseVideoRecorder::push_bgra_frame);
  ClassDB::bind_method(D_METHOD("push_audio_pcm", "stereo_f32", "sample_rate"),
                       &PlayhouseVideoRecorder::push_audio_pcm);
  ClassDB::bind_method(D_METHOD("get_state"), &PlayhouseVideoRecorder::get_state);
  ClassDB::bind_method(D_METHOD("get_elapsed_sec"), &PlayhouseVideoRecorder::get_elapsed_sec);
  ClassDB::bind_method(D_METHOD("get_stats"), &PlayhouseVideoRecorder::get_stats);

  ADD_SIGNAL(MethodInfo("recording_finished",
                        PropertyInfo(Variant::BOOL, "ok"),
                        PropertyInfo(Variant::STRING, "output_path"),
                        PropertyInfo(Variant::STRING, "error")));
}

void PlayhouseVideoRecorder::_process(double /*delta*/) {
  RecordResult res;
  if (!recorder_.take_finished_result(res)) {
    return;
  }
  emit_signal("recording_finished",
              res.ok,
              String::utf8(res.output_path.c_str()),
              String::utf8(res.error.c_str()));
}

bool PlayhouseVideoRecorder::is_format_supported(const String& format) {
  return VideoFileRecorder::is_format_supported(format.utf8().get_data());
}

bool PlayhouseVideoRecorder::start(const Dictionary& config) {
  RecordConfig cfg;
  if (config.has("outputPath")) {
    cfg.output_path = String(config["outputPath"]).utf8().get_data();
  }
  if (config.has("format")) {
    cfg.format = String(config["format"]).utf8().get_data();
  }
  if (config.has("width")) {
    cfg.width = static_cast<int>(config["width"]);
  }
  if (config.has("height")) {
    cfg.height = static_cast<int>(config["height"]);
  }
  if (config.has("fps")) {
    cfg.fps = static_cast<int>(config["fps"]);
  }
  if (config.has("videoBitrateBps")) {
    cfg.video_bitrate_bps = static_cast<int>(config["videoBitrateBps"]);
  }
  if (config.has("audioSampleRate")) {
    cfg.audio_sample_rate = static_cast<int>(config["audioSampleRate"]);
  }
  if (config.has("audioBitrateBps")) {
    cfg.audio_bitrate_bps = static_cast<int>(config["audioBitrateBps"]);
  }
  return recorder_.start(cfg);
}

void PlayhouseVideoRecorder::stop_async() {
  recorder_.stop_async();
}

void PlayhouseVideoRecorder::push_rgba_frame(const PackedByteArray& rgba, int src_w, int src_h,
                                             int crop_x, int crop_y, int crop_w, int crop_h,
                                             int64_t pts_us) {
  recorder_.push_frame(rgba.ptr(), static_cast<size_t>(rgba.size()),
                       src_w, src_h, crop_x, crop_y, crop_w, crop_h, pts_us, false);
}

void PlayhouseVideoRecorder::push_bgra_frame(const PackedByteArray& bgra, int src_w, int src_h,
                                             int crop_x, int crop_y, int crop_w, int crop_h,
                                             int64_t pts_us) {
  recorder_.push_frame(bgra.ptr(), static_cast<size_t>(bgra.size()),
                       src_w, src_h, crop_x, crop_y, crop_w, crop_h, pts_us, true);
}

void PlayhouseVideoRecorder::push_audio_pcm(const PackedFloat32Array& stereo_f32, int sample_rate) {
  recorder_.push_audio_pcm(stereo_f32.ptr(), static_cast<size_t>(stereo_f32.size()), sample_rate);
}

String PlayhouseVideoRecorder::get_state() const {
  return String::utf8(recorder_.state_string().c_str());
}

double PlayhouseVideoRecorder::get_elapsed_sec() const {
  return recorder_.elapsed_sec();
}

Dictionary PlayhouseVideoRecorder::get_stats() const {
  const RecordStats st = recorder_.stats();
  Dictionary out;
  out["state"] = String::utf8(st.state.c_str());
  out["format"] = String::utf8(st.format.c_str());
  out["encoderName"] = String::utf8(st.encoder_name.c_str());
  out["outputPath"] = String::utf8(st.output_path.c_str());
  out["elapsedSec"] = st.elapsed_sec;
  out["width"] = st.width;
  out["height"] = st.height;
  out["fps"] = st.fps;
  out["encodedFrames"] = static_cast<int64_t>(st.encoded_frames);
  out["droppedFrames"] = static_cast<int64_t>(st.dropped_frames);
  return out;
}

} // namespace godot
