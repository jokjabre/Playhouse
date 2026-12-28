#pragma once

#include "video_file_recorder.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class PlayhouseVideoRecorder : public Node {
  GDCLASS(PlayhouseVideoRecorder, Node)

 public:
  PlayhouseVideoRecorder();
  ~PlayhouseVideoRecorder() override;

  void _process(double delta) override;

  static bool is_format_supported(const String& format);
  bool start(const Dictionary& config);
  void stop_async();

  void push_rgba_frame(const PackedByteArray& rgba, int src_w, int src_h,
                       int crop_x, int crop_y, int crop_w, int crop_h, int64_t pts_us);
  void push_bgra_frame(const PackedByteArray& bgra, int src_w, int src_h,
                       int crop_x, int crop_y, int crop_w, int crop_h, int64_t pts_us);
  void push_audio_pcm(const PackedFloat32Array& stereo_f32, int sample_rate);

  String get_state() const;
  double get_elapsed_sec() const;
  Dictionary get_stats() const;

 protected:
  static void _bind_methods();

 private:
  playhouse::stream::VideoFileRecorder recorder_;
};

} // namespace godot
