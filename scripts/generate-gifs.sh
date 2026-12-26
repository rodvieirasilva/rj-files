#!/usr/bin/env bash
# Generate deterministic animated GIFs for RJ Files documentation using headless
# Chromium and FFmpeg (never touches a physical Android TV / ADB device).
#
# Usage:
#   ./scripts/generate-gifs.sh [--out-dir DIR] [--keep-frames DIR]
#
# Dependencies:
#   chromium (or google-chrome), ffmpeg
#
# Exit codes:
#   0  Success
#   1  Runtime or dependency error
#   2  Invalid CLI usage

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RENDERER_HTML="${SCRIPT_DIR}/gif-renderer.html"

OUT_DIR="${REPO_ROOT}/docs/gifs"
KEEP_FRAMES_DIR=""
CHROMIUM_BIN="${CHROMIUM_BIN:-}"
WORK_DIR=""

log() {
  printf '[generate-gifs] %s\n' "$*" >&2
}

die() {
  printf '[generate-gifs] ERROR: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: ./scripts/generate-gifs.sh [--out-dir DIR] [--keep-frames DIR] [-h|--help]

Options:
  --out-dir DIR      Output directory for GIFs (default: docs/gifs)
  --keep-frames DIR  Copy rendered PNG frames into DIR for inspection
  -h, --help         Show this help message
EOF
}

cleanup() {
  if [[ -n "${WORK_DIR}" && -d "${WORK_DIR}" ]]; then
    rm -rf -- "${WORK_DIR}"
  fi
}

trap cleanup EXIT
trap 'printf "[generate-gifs] ERROR: %s:%d: %s failed\n" "${BASH_SOURCE[0]}" "${LINENO}" "${BASH_COMMAND}" >&2' ERR
trap 'exit 130' INT TERM

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --out-dir)
        [[ $# -ge 2 ]] || {
          usage
          exit 2
        }
        OUT_DIR="$2"
        shift 2
        ;;
      --keep-frames)
        [[ $# -ge 2 ]] || {
          usage
          exit 2
        }
        KEEP_FRAMES_DIR="$2"
        shift 2
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        printf '[generate-gifs] ERROR: Unknown option: %s\n' "$1" >&2
        usage
        exit 2
        ;;
    esac
  done
}

resolve_deps() {
  if [[ -z "${CHROMIUM_BIN}" ]]; then
    if command -v chromium >/dev/null 2>&1; then
      CHROMIUM_BIN="$(command -v chromium)"
    elif command -v google-chrome >/dev/null 2>&1; then
      CHROMIUM_BIN="$(command -v google-chrome)"
    elif command -v chromium-browser >/dev/null 2>&1; then
      CHROMIUM_BIN="$(command -v chromium-browser)"
    else
      die "Missing dependency: chromium (or google-chrome)"
    fi
  fi

  command -v ffmpeg >/dev/null 2>&1 || die "Missing dependency: ffmpeg"
  [[ -f "${RENDERER_HTML}" ]] || die "Missing template: ${RENDERER_HTML}"
}

render_frame() {
  local scene="$1"
  local frame_idx="$2"
  local out_png="$3"
  local url="file://${RENDERER_HTML}?scene=${scene}&frame=${frame_idx}"

  "${CHROMIUM_BIN}" \
    --headless \
    --disable-gpu \
    --no-sandbox \
    --hide-scrollbars \
    --force-device-scale-factor=1 \
    --window-size=960,540 \
    --screenshot="${out_png}" \
    "${url}" >/dev/null 2>&1

  [[ -s "${out_png}" ]] || die "Chromium did not write frame: ${out_png}"
}

build_gif() {
  local scene="$1"
  shift
  local durations=("$@")
  local scene_dir="${WORK_DIR}/${scene}"
  local concat_file="${scene_dir}/frames.txt"
  local palette_png="${scene_dir}/palette.png"
  local tmp_gif="${scene_dir}/${scene}.gif"
  local final_gif="${OUT_DIR}/${scene}.gif"

  mkdir -p -- "${scene_dir}"
  : >"${concat_file}"

  local i=0
  local last_png=""
  local frame_png=""
  local padded=""
  for dur in "${durations[@]}"; do
    printf -v padded '%02d' "${i}"
    frame_png="${scene_dir}/frame-${padded}.png"
    render_frame "${scene}" "${i}" "${frame_png}"
    printf "file '%s'\nduration %s\n" "${frame_png}" "${dur}" >>"${concat_file}"
    last_png="${frame_png}"
    i=$((i + 1))
  done
  # Repeat final file entry so FFmpeg concat honors the last frame's duration.
  printf "file '%s'\n" "${last_png}" >>"${concat_file}"

  if [[ -n "${KEEP_FRAMES_DIR}" ]]; then
    mkdir -p -- "${KEEP_FRAMES_DIR}/${scene}"
    cp -- "${scene_dir}"/frame-*.png "${KEEP_FRAMES_DIR}/${scene}/"
  fi

  ffmpeg -y -v error \
    -f concat -safe 0 -i "${concat_file}" \
    -vf "palettegen=max_colors=128:stats_mode=diff" \
    "${palette_png}"

  ffmpeg -y -v error \
    -f concat -safe 0 -i "${concat_file}" \
    -i "${palette_png}" \
    -lavfi "paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
    -loop 0 \
    "${tmp_gif}"

  mv -- "${tmp_gif}" "${final_gif}"
  log "Generated ${final_gif} ($(du -h -- "${final_gif}" | cut -f1))"
}

main() {
  parse_args "$@"
  resolve_deps

  WORK_DIR="$(mktemp -d)"
  mkdir -p -- "${OUT_DIR}"

  # Scene 1: D-pad folder selection (OPEN_DOCUMENT_TREE)
  build_gif "select-folder" 1.00 0.50 0.50 0.70 0.30 1.25 0.30 1.90

  # Scene 2: Create folder & auto-focus SELECT THIS FOLDER (+ NEW FOLDER)
  build_gif "new-folder" 0.90 0.45 0.65 0.30 0.65 0.45 0.65 0.85 0.30 1.90

  # Scene 3: Resilient internal fallback when USB/SD is unplugged
  build_gif "no-usb-fallback" 1.10 0.65 0.30 1.05 0.60 0.65 0.65 0.55 1.85
}

main "$@"
