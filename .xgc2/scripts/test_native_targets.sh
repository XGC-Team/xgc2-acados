#!/usr/bin/env bash
# Exercise the CMake configure step of both native build entrypoints offline.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
scripts="$tmp/product/.xgc2/scripts"
mkdir -p "$scripts" "$tmp/bin"
cp "$repo_root/acados.lock" "$tmp/product/"
cp "$repo_root"/.xgc2/scripts/{build_acados,test_acados_native_c,native_build_config}.sh "$scripts/"
printf '#!/bin/sh\nexit 0\n' > "$scripts/fetch_acados.sh"
cat > "$tmp/bin/uname" <<'SH'
#!/bin/sh
test "$1" = -m && printf '%s\n' "$TEST_MACHINE"
SH
cat > "$tmp/bin/cmake" <<'SH'
#!/bin/sh
printf '%s\n' "$@" > "$TEST_CMAKE_ARGS"
exit 42
SH
chmod +x "$scripts/fetch_acados.sh" "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
export TEST_CMAKE_ARGS="$tmp/cmake-args"

check_configure() {
  local entry="$1" machine="$2" request="$3" hpipm="$4" expected="$5" status=0
  rm -f "$TEST_CMAKE_ARGS"
  env -i PATH="$PATH" TEST_CMAKE_ARGS="$TEST_CMAKE_ARGS" \
    TEST_MACHINE="$machine" BLASFEO_TARGET="$request" HPIPM_TARGET="$hpipm" \
    "$scripts/$entry" > "$tmp/log" 2>&1 || status=$?
  if [[ -z "$expected" ]]; then
    [[ "$status" == 1 && ! -e "$TEST_CMAKE_ARGS" ]]
    grep -Fq 'Unsupported native architecture' "$tmp/log"
    return
  fi
  if [[ "$status" != 42 ]]; then
    cat "$tmp/log" >&2
    echo "$entry on $machine did not reach CMake configure" >&2
    return 1
  fi
  grep -Fxq -- "-DBLASFEO_TARGET=$expected" "$TEST_CMAKE_ARGS"
  grep -Fxq -- "-DHPIPM_TARGET=${hpipm:-GENERIC}" "$TEST_CMAKE_ARGS"
  grep -Fxq -- "-DLA=HIGH_PERFORMANCE" "$TEST_CMAKE_ARGS"
}

for entry in build_acados.sh test_acados_native_c.sh; do
  for machine in aarch64 arm64; do
    check_configure "$entry" "$machine" '' '' ARMV8A_ARM_CORTEX_A53
  done
  for machine in x86_64 amd64; do
    check_configure "$entry" "$machine" '' '' X64_AUTOMATIC
  done
  check_configure "$entry" x86_64 GENERIC AVX GENERIC
  check_configure "$entry" unknown '' '' ''
  check_configure "$entry" unknown GENERIC '' GENERIC
done

# Stage the native output in a new process. Only the build may declare an
# override; an external SDK without build metadata keeps the package defaults.
source_dir="$tmp/source"
native_root="$tmp/native"
sdk_root="$tmp/sdk"
mkdir -p "$source_dir/interfaces/acados_template/acados_template" "$tmp/modules/casadi"
touch "$source_dir/interfaces/acados_template/acados_template/__init__.py"
touch "$tmp/modules/"{deprecated,typing_extensions,wrapt}.py
printf "__version__ = '3.7.2'\n" > "$tmp/modules/casadi/__init__.py"
cp "$scripts/fetch_acados.sh" "$scripts/build_t_renderer.sh"
cp "$scripts/fetch_acados.sh" "$tmp/bin/cmake"
for request in GENERIC ''; do
  env -i PATH="$PATH" TEST_MACHINE=aarch64 BLASFEO_TARGET="$request" \
    XGC2_ACADOS_SOURCE_CACHE="$source_dir" XGC2_ACADOS_STAGE_DIR="$native_root" \
    "$scripts/build_acados.sh" > "$tmp/log"
  env -i PATH="$PATH" PYTHONPATH="$tmp/modules" PACKAGE_DISTRIBUTION=focal \
    BLASFEO_TARGET=UNRELATED "$repo_root/.xgc2/scripts/stage_sdk.sh" "$native_root" "$sdk_root" > "$tmp/log"
  installed="$sdk_root/opt/xgc2/acados/acados.lock"
  if [[ -n "$request" ]]; then
    grep -Fxq "BLASFEO_TARGET_OVERRIDE=$request" "$installed"
  elif grep -q '^BLASFEO_TARGET_OVERRIDE=' "$installed"; then
    echo 'SDK staging recorded an override absent from the native build' >&2
    exit 1
  fi
done
echo "Native acados target selection and SDK target metadata passed."
