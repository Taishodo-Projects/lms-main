#!/usr/bin/env bash
# Download and extract the third-party packages listed in ThirdParty.txt (Linux/macOS/Git Bash).
#
# Usage: ./update_3rd.sh [--target <OS>-<ARCH>] [--force]
#
#   --target <OS>-<ARCH>   Section of ThirdParty.txt to use, e.g. Linux-AMD64, MacOS-ARM64.
#                          Default: detected from this machine.
#   --force                Download and extract again even if a package is up to date.
#
# A package is installed again when its file changed at the source, even under the same URL
# (e.g. a release asset uploaded again). Checked from the ETag / Last-Modified / Content-Length
# HTTP headers of a URL, or the SHA-256 of a local file. Files that the new version no longer
# has are left in place.
#
# ThirdParty.txt format:
#   [ <OS> - <ARCH> ]      OS = Windows | Linux | MacOS, ARCH = AMD64 | ARM64 (case and spaces ignored)
#   <url-or-path>          one zip per line, extracted as-is into ThirdParty/
#   # comment

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$ROOT_DIR/ThirdParty.txt"
OUT_DIR="$ROOT_DIR/ThirdParty"
DOWNLOAD_DIR="$OUT_DIR/.downloads"
MARKER_DIR="$OUT_DIR/.installed"

TARGET=""
FORCE=0

# The comment block at the top of this file.
usage() {
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
}

die() {
    echo "[ERROR] $*" >&2
    exit 1
}

# "[ Linux - AMD64 ]" / "Linux-AMD64" -> "linux-amd64"
normalize() {
    local s="${1//[[:space:]]/}"
    s="${s#\[}"
    s="${s%\]}"
    printf '%s' "$s" | tr '[:upper:]' '[:lower:]'
}

detect_target() {
    local os arch
    case "$(uname -s)" in
        Linux*)               os=linux ;;
        Darwin*)              os=macos ;;
        MINGW*|MSYS*|CYGWIN*) os=windows ;;
        *) return 1 ;;
    esac
    case "$(uname -m)" in
        x86_64|amd64)  arch=amd64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) return 1 ;;
    esac
    echo "$os-$arch"
}

# File name of a URL or path, without query string / fragment.
zip_name_of() {
    local s="${1%%[?#]*}"
    s="${s##*/}"
    printf '%s' "${s##*\\}"
}

# Absolute path of a local source: absolute as-is (or a Windows drive in Git Bash),
# otherwise relative to ThirdParty.txt.
local_path() {
    case "$1" in
        /*|[A-Za-z]:*) printf '%s' "$1" ;;
        *)             printf '%s' "$ROOT_DIR/$1" ;;
    esac
}

# Version stamp of a URL: ETag, Last-Modified and Content-Length of the final response (after
# redirects), quotes removed. Same format as update_3rd.cmd, so both can share ThirdParty/.
# Prints nothing when the server cannot be reached or sends neither ETag nor Last-Modified.
remote_stamp() {
    local headers
    if command -v curl >/dev/null 2>&1; then
        headers="$(curl -fsIL --retry 2 --connect-timeout 15 --max-time 60 "$1" 2>/dev/null)" || return 0
    elif command -v wget >/dev/null 2>&1; then
        headers="$(wget -S --spider --timeout=15 "$1" 2>&1)" || return 0
    else
        return 0
    fi
    printf '%s\n' "$headers" | tr -d '\r' | awk '
        { sub(/^[ \t]+/, "") }
        /^HTTP\// { etag = ""; modified = ""; length_ = ""; next }
        {
            name = tolower($0); sub(/:.*/, "", name)
            value = $0; sub(/^[^:]*:[ \t]*/, "", value); gsub(/"/, "", value)
        }
        name == "etag"           { etag = value }
        name == "last-modified"  { modified = value }
        name == "content-length" { length_ = value }
        END {
            if (etag != "" || modified != "")
                printf "etag=%s; last-modified=%s; length=%s", etag, modified, length_
        }'
}

# Version stamp of a local file: its SHA-256. Prints nothing if the file does not exist.
local_stamp() {
    [[ -f "$1" ]] || return 0
    local sum
    if command -v sha256sum >/dev/null 2>&1; then
        sum="$(sha256sum < "$1")"
    elif command -v shasum >/dev/null 2>&1; then
        sum="$(shasum -a 256 < "$1")"
    else
        return 0
    fi
    printf 'sha256=%s' "${sum%% *}" | tr '[:upper:]' '[:lower:]'
}

# fetch <url-or-path> <dest-file>
fetch() {
    local src="$1" dest="$2"
    if [[ "$src" == *://* ]]; then
        if command -v curl >/dev/null 2>&1; then
            local progress=(--progress-bar)
            [[ -t 2 ]] || progress=(-sS)   # no progress bar in logs
            curl -fL --retry 3 "${progress[@]}" -o "$dest" "$src"
        elif command -v wget >/dev/null 2>&1; then
            wget -O "$dest" "$src"
        else
            die "curl or wget is required to download $src"
        fi
    else
        cp "$(local_path "$src")" "$dest"
    fi
}

# extract <zip> <dest-dir>
extract() {
    if command -v unzip >/dev/null 2>&1; then
        unzip -q -o "$1" -d "$2"
    elif command -v python3 >/dev/null 2>&1; then
        python3 -m zipfile -e "$1" "$2"
    else
        die "unzip or python3 is required to extract $1"
    fi
}

# install_package <url-or-path>
install_package() {
    local src="$1"
    local name
    name="$(zip_name_of "$src")"
    local zip="$DOWNLOAD_DIR/$name"
    local marker="$MARKER_DIR/$name"

    local stamp
    if [[ "$src" == *://* ]]; then
        stamp="$(remote_stamp "$src")"
    else
        stamp="$(local_stamp "$(local_path "$src")")"
    fi

    # The marker holds the source (line 1) and the stamp (line 2) of the installed package, so a
    # changed URL with the same file name, or a new file behind the same URL, is installed again.
    if [[ $FORCE -eq 0 && -f "$marker" ]]; then
        local old_src="" old_stamp=""
        { IFS= read -r old_src; IFS= read -r old_stamp; } < "$marker" || true
        old_src="${old_src%$'\r'}"         # written by update_3rd.cmd
        old_stamp="${old_stamp%$'\r'}"
        if [[ "$old_src" == "$src" ]]; then
            if [[ -z "$stamp" ]]; then
                echo "[WARN] $name: cannot check the source for a newer file, keeping the installed one"
                return 0
            fi
            if [[ "$old_stamp" == "$stamp" ]]; then
                echo "--- $name: up to date, skipped"
                return 0
            fi
            if [[ -n "$old_stamp" ]]; then
                echo "--- $name: changed at the source, installing again"
            else
                echo "--- $name: installed without a version stamp, installing again"
            fi
        fi
    fi

    rm -f "$zip.part"
    echo "--- $name: fetching $src"
    if ! fetch "$src" "$zip.part"; then
        rm -f "$zip.part"
        die "$name: failed to fetch $src"
    fi
    mv -f "$zip.part" "$zip"

    echo "--- $name: extracting into $OUT_DIR"
    extract "$zip" "$OUT_DIR" || die "$name: failed to extract $zip"

    printf '%s\n%s\n' "$src" "$stamp" > "$marker"
    rm -f "$zip"
    echo "--- $name: done"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --target)
            [[ $# -ge 2 && -n "$2" ]] || die "Missing value for --target."
            TARGET="$2"
            shift 2
            ;;
        --force)
            FORCE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            die "Unknown argument: $1"
            ;;
    esac
done

[[ -f "$MANIFEST" ]] || die "Not found: $MANIFEST"

if [[ -z "$TARGET" ]]; then
    TARGET="$(detect_target)" || die "Cannot detect target for $(uname -s)-$(uname -m). Use --target <OS>-<ARCH>."
fi
TARGET="$(normalize "$TARGET")"

echo "=== Target:   $TARGET"
echo "=== Manifest: $MANIFEST"
echo "=== Output:   $OUT_DIR"

# Read the manifest first so a malformed line fails before anything is downloaded.
sources=()
section=""
has_target_section=0
line_no=0
while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    line="${line%$'\r'}"
    [[ $line_no -eq 1 ]] && line="${line#$'\xEF\xBB\xBF'}"   # UTF-8 BOM
    entry=""
    read -r entry _ <<< "$line" || true

    [[ -z "$entry" || "$entry" == \#* ]] && continue

    if [[ "$entry" == \[* ]]; then
        key="${line//[[:space:]]/}"
        [[ "$key" == \[*\] ]] || die "ThirdParty.txt:$line_no: malformed section '$line'."
        section="$(normalize "$key")"
        [[ "$section" == "$TARGET" ]] && has_target_section=1
        continue
    fi

    [[ "$section" == "$TARGET" ]] || continue

    [[ -n "$(zip_name_of "$entry")" ]] || die "ThirdParty.txt:$line_no: no file name in '$entry'."
    sources+=("$entry")
done < "$MANIFEST"

[[ $has_target_section -eq 1 ]] || echo "[WARN] ThirdParty.txt has no section for $TARGET."

if [[ ${#sources[@]} -eq 0 ]]; then
    echo "[WARN] No packages to install for $TARGET."
    exit 0
fi

mkdir -p "$DOWNLOAD_DIR" "$MARKER_DIR"
for src in "${sources[@]}"; do
    install_package "$src"
done

echo "=== Third-party setup complete: ${#sources[@]} package(s) in $OUT_DIR"

# Packages built for Linux may ship a helper that installs their runtime libraries via apt.
if [[ "$TARGET" == linux-* && "$(uname -s)" == Linux* ]]; then
    for deps in "$OUT_DIR"/*/install_deps.sh; do
        if [[ -f "$deps" ]]; then
            echo "[HINT] Missing runtime libraries? Run: bash \"$deps\""
        fi
    done
fi
