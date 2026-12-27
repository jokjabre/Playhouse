# Helpers to temporarily hide the desktop-only playhouse_stream GDExtension
# from non-PC-Host Godot CLI invocations (Web export, Android APK, headless
# tests, preview renders, and gis-godot.sh) where FFmpeg/Opus runtime libs
# matching the compiled .so may be absent or have a different SONAME.

_PLAYHOUSE_GDEXT_ENTRY="res://gdext/playhouse_stream/playhouse_stream.gdextension"
_PLAYHOUSE_GDEXT_IGNORE_CREATED="0"
_PLAYHOUSE_GDEXT_IGNORE_PATH=""

playhouse_disable_stream_gdext() {
  local project_dir="$1"
  local gdext_dir="${project_dir}/gdext/playhouse_stream"
  local ignore_file="${gdext_dir}/.gdignore"
  local ext_list="${project_dir}/.godot/extension_list.cfg"

  if [[ -d "${gdext_dir}" && ! -f "${ignore_file}" ]]; then
    : > "${ignore_file}"
    _PLAYHOUSE_GDEXT_IGNORE_CREATED="1"
    _PLAYHOUSE_GDEXT_IGNORE_PATH="${ignore_file}"
  fi

  if [[ -f "${ext_list}" ]]; then
    local filtered=""
    filtered="$(grep -vxF "${_PLAYHOUSE_GDEXT_ENTRY}" "${ext_list}" || true)"
    if [[ -n "${filtered}" ]]; then
      local tmp_file="${ext_list}.tmp.$$"
      printf '%s\n' "${filtered}" > "${tmp_file}"
      mv -f "${tmp_file}" "${ext_list}"
    else
      rm -f "${ext_list}"
    fi
  fi
}

playhouse_restore_stream_gdext() {
  if [[ "${_PLAYHOUSE_GDEXT_IGNORE_CREATED}" == "1" && -n "${_PLAYHOUSE_GDEXT_IGNORE_PATH}" ]]; then
    rm -f "${_PLAYHOUSE_GDEXT_IGNORE_PATH}"
  fi
  _PLAYHOUSE_GDEXT_IGNORE_CREATED="0"
  _PLAYHOUSE_GDEXT_IGNORE_PATH=""
}
