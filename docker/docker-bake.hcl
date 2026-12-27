group "default" {
  targets = ["pc-host"]
}

target "godot-android" {
  context    = "docker/godot-android"
  dockerfile = "Dockerfile"
  tags       = ["playhouse-godot-android"]
}

target "godot-android-ci" {
  inherits   = ["godot-android"]
  cache-from = ["type=gha,scope=godot-android"]
}

target "pc-host" {
  context    = "docker/pc-host"
  dockerfile = "Dockerfile"
  contexts = {
    playhouse-godot-android = "target:godot-android"
  }
  tags = ["playhouse-pc-host"]
}

target "pc-host-ci" {
  inherits = ["pc-host"]
  contexts = {
    playhouse-godot-android = "target:godot-android-ci"
  }
  tags = ["playhouse-pc-host:ci"]
  cache-from = [
    "type=gha,scope=pc-host",
    "type=gha,scope=godot-android",
  ]
  cache-to = [
    "type=gha,scope=pc-host,mode=max",
  ]
  output = ["type=docker"]
}
