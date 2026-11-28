#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"

source_dir="${XGC2_ACADOS_SOURCE_CACHE:-${repo_root}/third_party/acados}"
build_dir="${XGC2_ACADOS_NATIVE_TEST_BUILD_DIR:-${repo_root}/.ci/build/acados-native-c}"
install_prefix="${XGC2_ACADOS_NATIVE_TEST_INSTALL_PREFIX:-${repo_root}/.ci/native-c-install}"
jobs="${ACADOS_NATIVE_TEST_JOBS:-${ACADOS_VENDOR_JOBS:-2}}"

source "${script_dir}/native_build_config.sh"

export ACADOS_VENDOR_GIT_REPOSITORY="${acados_repository}"
export ACADOS_VENDOR_GIT_TAG="${acados_git_tag}"
export ACADOS_VENDOR_SOURCE_DIR="${source_dir}"
"${script_dir}/fetch_acados.sh"

rm -rf "${build_dir}" "${install_prefix}"
mkdir -p "${build_dir}" "${install_prefix}"

cmake -S "${source_dir}" -B "${build_dir}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="${install_prefix}" \
  -DACADOS_WITH_PYTHON=OFF \
  -DACADOS_WITH_QPOASES="${acados_with_qpoases}" \
  -DACADOS_WITH_OSQP="${acados_with_osqp}" \
  -DACADOS_UNIT_TESTS=ON \
  -DACADOS_OCTAVE=OFF \
  -DLA=HIGH_PERFORMANCE \
  -DBLASFEO_TARGET="${blasfeo_target}" \
  -DHPIPM_TARGET="${hpipm_target}" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5

cmake --build "${build_dir}" --config Release -- -j"${jobs}"
cmake --install "${build_dir}" --config Release

export ACADOS_SOURCE_DIR="${install_prefix}"
export ACADOS_INSTALL_DIR="${install_prefix}"
export LD_LIBRARY_PATH="${install_prefix}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"

cd "${build_dir}"
if ! LC_ALL=C ctest -C Release -N -R '^unit_tests$' | grep -Fxq 'Total Tests: 1'; then
  echo "acados unit_tests is not registered in ${build_dir}" >&2
  exit 1
fi
ctest -C Release --output-on-failure -j"${jobs}"
