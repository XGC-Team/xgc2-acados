# Shared by the native package build and upstream C/C++ tests.
read_lock() {
  local key="$1"
  local default_value="$2"
  local value
  value="$(grep -E "^${key}=" "${repo_root}/acados.lock" | tail -n1 | cut -d= -f2- || true)"
  if [[ -z "${value}" ]]; then
    value="${default_value}"
  fi
  printf '%s\n' "${value}"
}

acados_repository="$(read_lock ACADOS_REPOSITORY https://github.com/acados/acados.git)"
acados_sha="$(read_lock ACADOS_SHA "")"
acados_with_qpoases="$(read_lock ACADOS_WITH_QPOASES ON)"
acados_with_osqp="$(read_lock ACADOS_WITH_OSQP ON)"
blasfeo_target="${BLASFEO_TARGET:-}"
if [[ -z "${blasfeo_target}" ]]; then
  arch="$(uname -m)"
  case "${arch}" in
    aarch64|arm64) lock_key=BLASFEO_TARGET_ARM64 ;;
    x86_64|amd64) lock_key=BLASFEO_TARGET_AMD64 ;;
    *)
      echo "Unsupported native architecture ${arch}; specify BLASFEO_TARGET" >&2
      exit 1
      ;;
  esac
  blasfeo_target="$(read_lock "${lock_key}" "")"
  if [[ -z "${blasfeo_target}" ]]; then
    echo "acados.lock must define ${lock_key}" >&2
    exit 1
  fi
fi
hpipm_target="${HPIPM_TARGET:-$(read_lock HPIPM_TARGET GENERIC)}"

if [[ ! "${acados_sha}" =~ ^[0-9a-f]{40}$ ]]; then
  echo "acados.lock must pin an exact upstream commit SHA" >&2
  exit 1
fi
acados_git_tag="${acados_sha}"
