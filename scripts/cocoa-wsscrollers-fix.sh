#!/usr/bin/env bash
# Shared helper sourced by scripts/build-macos.sh and scripts/gen-static-lib-macos.sh
# to apply and safely restore the LAB-21 Lazarus 4.4 CocoaWSScrollers UAF patch.

_LAZ_COCOA_FIX_OWNER=0
_LAZ_COCOA_FIX_BACKUP=""
_LAZ_COCOA_LCL_UNIT_DIR=""

laz_cocoa_fix_restore() {
  if [[ "${_LAZ_COCOA_FIX_OWNER:-0}" -eq 1 && -n "${_LAZ_COCOA_FIX_BACKUP:-}" && -n "${_LAZ_COCOA_LCL_UNIT_DIR:-}" ]]; then
    for fname in cocoawsscrollers.ppu cocoawsscrollers.o libpcocoawsscrollers.a; do
      if [[ -f "${_LAZ_COCOA_FIX_BACKUP}/${fname}" ]]; then
        mv -f "${_LAZ_COCOA_FIX_BACKUP}/${fname}" "${_LAZ_COCOA_LCL_UNIT_DIR}/${fname}"
      fi
    done
    rm -rf "${_LAZ_COCOA_FIX_BACKUP}"
    _LAZ_COCOA_FIX_BACKUP=""
    _LAZ_COCOA_LCL_UNIT_DIR=""
    _LAZ_COCOA_FIX_OWNER=0
    unset LAZCPP_COCOA_FIX_ACTIVE
  fi
}

laz_cocoa_fix_apply() {
  local root="$1"
  local arch="$2"
  local fpc_cpu="$3"
  local laz_tag="$4"
  local laz_root="${5:-}"

  # Nested invocation (e.g. build-macos.sh --static calling gen-static-lib-macos.sh)
  if [[ "${LAZCPP_COCOA_FIX_ACTIVE:-0}" == "1" ]]; then
    return 0
  fi

  if [[ -z "$laz_root" ]]; then
    local lazbuild_bin
    lazbuild_bin="$(command -v lazbuild || true)"
    if [[ -n "$lazbuild_bin" && -d "$(dirname "$lazbuild_bin")/lcl/units/${laz_tag}" ]]; then
      laz_root="$(dirname "$lazbuild_bin")"
    else
      for cand in /Applications/Lazarus "$HOME/lazarus-4.4" /opt/lazarus; do
        if [[ -d "${cand}/lcl/units/${laz_tag}" ]]; then
          laz_root="$cand"
          break
        fi
      done
    fi
  fi
  if [[ -z "$laz_root" ]]; then
    return 0
  fi

  local cocoa_src="${laz_root}/lcl/interfaces/cocoa/cocoawsscrollers.pas"
  local cocoa_unit_dir="${laz_root}/lcl/units/${laz_tag}/cocoa"
  if [[ ! -f "$cocoa_src" || ! -d "$cocoa_unit_dir" ]]; then
    return 0
  fi
  if [[ ! -w "$cocoa_unit_dir" ]]; then
    echo "WARN: ${cocoa_unit_dir} is not writable; skipping LAB-21 cocoawsscrollers.pas patch" >&2
    return 0
  fi

  local fix_dir="${root}/build/cocoa-fix/${arch}"
  rm -rf "$fix_dir"
  mkdir -p "${fix_dir}/units"

  local fix_rc=0
  python3 "${root}/scripts/fix-cocoa-wsscrollers.py" "$cocoa_src" "${fix_dir}/cocoawsscrollers.pas" || fix_rc=$?
  if [[ "$fix_rc" -eq 10 ]]; then
    return 0
  elif [[ "$fix_rc" -ne 0 ]]; then
    echo "FAIL: fix-cocoa-wsscrollers.py exited with ${fix_rc}" >&2
    return "$fix_rc"
  fi

  local fpc_bin
  fpc_bin="$(command -v fpc || echo /usr/local/bin/fpc)"
  "$fpc_bin" "-P${fpc_cpu}" -Tdarwin -MObjFPC -Scghi -O3 -CX -XX -vh- -vn- \
    -dLCL -dLCLcocoa -dcocoa -dNoCarbon \
    "-Fu${cocoa_unit_dir}" \
    "-Fu${laz_root}/lcl/units/${laz_tag}" \
    "-Fu${laz_root}/components/freetype/lib/${laz_tag}" \
    "-Fu${laz_root}/components/lazutils/lib/${laz_tag}" \
    "-Fu${laz_root}/packager/units/${laz_tag}" \
    "-FU${fix_dir}/units" \
    "${fix_dir}/cocoawsscrollers.pas"

  if [[ ! -f "${fix_dir}/units/cocoawsscrollers.ppu" || ! -f "${fix_dir}/units/cocoawsscrollers.o" ]]; then
    echo "FAIL: patched cocoawsscrollers.{ppu,o} not produced" >&2
    return 1
  fi

  _LAZ_COCOA_FIX_BACKUP="${fix_dir}/backup"
  _LAZ_COCOA_LCL_UNIT_DIR="$cocoa_unit_dir"
  _LAZ_COCOA_FIX_OWNER=1
  export LAZCPP_COCOA_FIX_ACTIVE=1
  mkdir -p "$_LAZ_COCOA_FIX_BACKUP"
  # Register restore trap BEFORE mutating $cocoa_unit_dir.
  trap laz_cocoa_fix_restore EXIT INT TERM
  ls -la "${cocoa_unit_dir}"/*scroller* 2>/dev/null || true
  for fname in cocoawsscrollers.ppu cocoawsscrollers.o libpcocoawsscrollers.a; do
    [[ -f "${cocoa_unit_dir}/${fname}" ]] && cp -p "${cocoa_unit_dir}/${fname}" "${_LAZ_COCOA_FIX_BACKUP}/"
    if [[ -f "${fix_dir}/units/${fname}" ]]; then
      cp -f "${fix_dir}/units/${fname}" "${cocoa_unit_dir}/${fname}"
    elif [[ "$fname" == "libpcocoawsscrollers.a" && -f "${cocoa_unit_dir}/${fname}" ]]; then
      rm -f "${cocoa_unit_dir}/${fname}"
    fi
  done
  echo "LAB-21: temporarily installed patched cocoawsscrollers.{ppu,o,a} for ${arch} build"
}

laz_cocoa_fix_verify_artifact() {
  local artifact="$1"
  if [[ "${LAZCPP_COCOA_FIX_ACTIVE:-0}" != "1" ]]; then
    return 0
  fi
  local nm_hits str_hits
  nm_hits="$(nm "$artifact" 2>/dev/null | grep -c "TCONTROLFREEWATCHER" || true)"
  str_hits="$(strings "$artifact" 2>/dev/null | grep -c "TControlFreeWatcher" || true)"
  if [[ "$nm_hits" -gt 0 || "$str_hits" -gt 0 ]]; then
    echo "PASS: verified LAB-21 TControlFreeWatcher in ${artifact} (nm=${nm_hits}, strings=${str_hits})"
  else
    echo "DIAG: nm scroller matches in ${artifact}:" >&2
    nm "$artifact" 2>/dev/null | grep -i -E "scroller|asynclcl" | sed -n '1,20p' >&2 || true
    echo "FAIL: LAB-21 TControlFreeWatcher NOT found in ${artifact}" >&2
    return 1
  fi
}
