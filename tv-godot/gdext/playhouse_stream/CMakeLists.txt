cmake_minimum_required(VERSION 3.20)
project(playhouse_stream VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

option(PLAYHOUSE_BUILD_GDEXT "Build the Godot 4.4 GDExtension shared library" ON)
option(PLAYHOUSE_BUILD_TESTS "Build standalone C++ unit and integration tests" ON)

set(GODOT_CPP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../deps/godot-cpp" CACHE PATH "Path to godot-cpp 4.4 checkout")
if(DEFINED ENV{GODOT_CPP_DIR} AND EXISTS "$ENV{GODOT_CPP_DIR}/CMakeLists.txt")
  set(GODOT_CPP_DIR "$ENV{GODOT_CPP_DIR}")
endif()

set(LIBDATACHANNEL_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../deps/libdatachannel" CACHE PATH "Path to libdatachannel checkout")
if(DEFINED ENV{LIBDATACHANNEL_DIR} AND EXISTS "$ENV{LIBDATACHANNEL_DIR}/CMakeLists.txt")
  set(LIBDATACHANNEL_DIR "$ENV{LIBDATACHANNEL_DIR}")
endif()

find_package(Threads REQUIRED)
find_package(PkgConfig REQUIRED)

# Pure protocol/ring-buffer core (zero external dependencies)
add_library(playhouse_stream_core STATIC
  src/stream_protocol_core.cpp
)
target_include_directories(playhouse_stream_core PUBLIC src)
target_link_libraries(playhouse_stream_core PUBLIC Threads::Threads)

# FFmpeg + Opus media encoders & file recorder
pkg_check_modules(AVCODEC REQUIRED IMPORTED_TARGET libavcodec)
pkg_check_modules(AVFORMAT REQUIRED IMPORTED_TARGET libavformat)
pkg_check_modules(AVUTIL REQUIRED IMPORTED_TARGET libavutil)
pkg_check_modules(SWRESAMPLE REQUIRED IMPORTED_TARGET libswresample)
pkg_check_modules(SWSCALE REQUIRED IMPORTED_TARGET libswscale)
pkg_check_modules(OPUS REQUIRED IMPORTED_TARGET opus)

add_library(playhouse_stream_media STATIC
  src/video_encoder.cpp
  src/video_file_recorder.cpp
  src/audio_encoder.cpp
)
target_include_directories(playhouse_stream_media PUBLIC src)
target_link_libraries(playhouse_stream_media PUBLIC
  playhouse_stream_core
  PkgConfig::AVCODEC
  PkgConfig::AVFORMAT
  PkgConfig::AVUTIL
  PkgConfig::SWRESAMPLE
  PkgConfig::SWSCALE
  PkgConfig::OPUS
  Threads::Threads
)

# libdatachannel transport + embedded HTTP signaling + LAN discovery
set(NO_EXAMPLES ON CACHE BOOL "" FORCE)
set(NO_TESTS ON CACHE BOOL "" FORCE)
set(NO_WEBSOCKET ON CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
if(EXISTS "${LIBDATACHANNEL_DIR}/CMakeLists.txt")
  add_subdirectory("${LIBDATACHANNEL_DIR}" "${CMAKE_BINARY_DIR}/libdatachannel" EXCLUDE_FROM_ALL)
  set(PLAYHOUSE_RTC_TARGET LibDataChannel::LibDataChannelStatic)
else()
  find_package(LibDataChannel REQUIRED)
  set(PLAYHOUSE_RTC_TARGET LibDataChannel::LibDataChannel)
endif()

add_library(playhouse_stream_transport STATIC
  src/webrtc_session.cpp
  src/http_signal_server.cpp
  src/lan_discovery.cpp
)
target_include_directories(playhouse_stream_transport PUBLIC src)
target_link_libraries(playhouse_stream_transport PUBLIC
  playhouse_stream_core
  ${PLAYHOUSE_RTC_TARGET}
  Threads::Threads
)

# Godot 4.4 GDExtension shared library
if(PLAYHOUSE_BUILD_GDEXT)
  if(NOT EXISTS "${GODOT_CPP_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "godot-cpp not found at ${GODOT_CPP_DIR}. Set GODOT_CPP_DIR or use docker/pc-host.")
  endif()
  add_subdirectory("${GODOT_CPP_DIR}" "${CMAKE_BINARY_DIR}/godot-cpp" EXCLUDE_FROM_ALL)

  add_library(playhouse_stream SHARED
    src/playhouse_stream_server.cpp
    src/playhouse_video_recorder.cpp
    src/register_types.cpp
  )
  target_include_directories(playhouse_stream PRIVATE src)
  target_link_libraries(playhouse_stream PRIVATE
    playhouse_stream_core
    playhouse_stream_media
    playhouse_stream_transport
    godot::cpp
  )
  set_target_properties(playhouse_stream PROPERTIES
    PREFIX "lib"
    OUTPUT_NAME "playhouse_stream.linux.${GODOTCPP_TARGET}.x86_64"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/bin"
    BUILD_RPATH "$ORIGIN/lib"
    INSTALL_RPATH "$ORIGIN/lib"
  )
endif()

# Standalone C++ unit & integration tests
if(PLAYHOUSE_BUILD_TESTS)
  enable_testing()

  add_executable(test_stream_core tests/test_core.cpp)
  target_link_libraries(test_stream_core PRIVATE playhouse_stream_core)
  add_test(NAME stream_core COMMAND test_stream_core)

  add_executable(test_encoders tests/test_encoders.cpp)
  target_link_libraries(test_encoders PRIVATE playhouse_stream_media)
  add_test(NAME stream_encoders COMMAND test_encoders)

  add_executable(test_recorder tests/test_recorder.cpp)
  target_link_libraries(test_recorder PRIVATE playhouse_stream_media)
  add_test(NAME stream_recorder COMMAND test_recorder)

  add_executable(test_transport tests/test_transport.cpp)
  target_link_libraries(test_transport PRIVATE playhouse_stream_transport)
  add_test(NAME stream_transport COMMAND test_transport)
endif()
