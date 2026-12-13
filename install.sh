#!/usr/bin/env bash
set -euo pipefail

REPO="${CODEX_COLLAB_REPO:-xunziqia/antigravity-codex-collab}"
REF="${CODEX_COLLAB_REF:-main}"
RAW_BASE_OVERRIDE="${CODEX_COLLAB_RAW_BASE:-}"

BIN_DIR="${HOME}/.local/bin"
SKILL_DIR="${HOME}/.gemini/config/skills/codex-collab"
DST_BIN="${BIN_DIR}/codex-run"
DST_SKILL="${SKILL_DIR}/SKILL.md"

UNINSTALL=0

usage() {
  cat <<'USAGE'
用法：
  # 远程一行安装（默认从 main 分支拉取）
  curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash

  # 指定分支/标签安装
  curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --ref v1.0.0

  # 卸载
  curl -fsSL https://raw.githubusercontent.com/xunziqia/antigravity-codex-collab/main/install.sh | bash -s -- --uninstall

  # 本地仓库目录运行
  ./install.sh [--uninstall]

选项：
  --ref <REF>     远程安装时指定 Git 分支、标签或提交哈希（默认：main）
  --uninstall     卸载已安装的 codex-run 脚本与 codex-collab Skill
  -h, --help      显示帮助信息
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    --ref)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "ERROR: --ref 需要提供一个分支、标签或提交哈希" >&2
        exit 1
      fi
      REF="$2"
      shift 2
      ;;
    *)
      echo "ERROR: 未知参数: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "$UNINSTALL" -eq 1 ]]; then
  rm -f "$DST_BIN"
  rm -rf "$SKILL_DIR"
  echo "已卸载："
  echo "  - ${DST_BIN}"
  echo "  - ${SKILL_DIR}"
  echo ""
  echo "提示：历史运行日志仍保留在 \${XDG_STATE_HOME:-\$HOME/.local/state}/codex-run/，如需清理可手动删除。"
  exit 0
fi

TMP_DIR=""
cleanup() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

download_file() {
  local url="$1"
  local dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$dest"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url"
  else
    echo "ERROR: 未找到 curl 或 wget，无法远程下载安装文件" >&2
    exit 1
  fi
}

SCRIPT_SOURCE="${BASH_SOURCE[0]:-}"
LOCAL_MODE=0
SCRIPT_DIR=""
if [[ -n "$SCRIPT_SOURCE" && -f "$SCRIPT_SOURCE" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd -P)"
  if [[ -f "$SCRIPT_DIR/bin/codex-run" && -f "$SCRIPT_DIR/skills/codex-collab/SKILL.md" ]]; then
    LOCAL_MODE=1
  fi
fi

TMP_DIR="$(mktemp -d)"
STAGE_BIN="${TMP_DIR}/codex-run"
STAGE_SKILL="${TMP_DIR}/SKILL.md"

if [[ "$LOCAL_MODE" -eq 1 ]]; then
  echo "正在从本地仓库安装：${SCRIPT_DIR}"
  cp "$SCRIPT_DIR/bin/codex-run" "$STAGE_BIN"
  cp "$SCRIPT_DIR/skills/codex-collab/SKILL.md" "$STAGE_SKILL"
else
  RAW_BASE="${RAW_BASE_OVERRIDE:-https://raw.githubusercontent.com/${REPO}/${REF}}"
  echo "正在从 GitHub 下载安装文件（${REPO}@${REF}）..."
  download_file "${RAW_BASE}/bin/codex-run" "$STAGE_BIN"
  download_file "${RAW_BASE}/skills/codex-collab/SKILL.md" "$STAGE_SKILL"
fi

if [[ ! -s "$STAGE_BIN" || ! -s "$STAGE_SKILL" ]]; then
  echo "ERROR: 下载或复制的安装文件为空，已中止安装" >&2
  exit 1
fi

if ! bash -n "$STAGE_BIN"; then
  echo "ERROR: codex-run 语法校验失败，已中止安装" >&2
  exit 1
fi

mkdir -p "$BIN_DIR" "$SKILL_DIR"

# 原子替换目标文件，避免半写入
cp "$STAGE_BIN" "${DST_BIN}.tmp.$$"
chmod 755 "${DST_BIN}.tmp.$$"
mv -f "${DST_BIN}.tmp.$$" "$DST_BIN"

cp "$STAGE_SKILL" "${DST_SKILL}.tmp.$$"
chmod 644 "${DST_SKILL}.tmp.$$"
mv -f "${DST_SKILL}.tmp.$$" "$DST_SKILL"

echo ""
echo "安装完成："
echo "  - 脚本：${DST_BIN}"
echo "  - Skill：${DST_SKILL}"
echo ""

# 环境自检
if command -v codex >/dev/null 2>&1 || [[ -x "${HOME}/.local/bin/codex" ]]; then
  CODEX_PATH="$(command -v codex 2>/dev/null || echo "${HOME}/.local/bin/codex")"
  echo "[OK] 检测到 Codex CLI：${CODEX_PATH}"
else
  echo "[提示] 未检测到 codex 命令，请先安装并登录本地 Codex CLI。"
fi

CODEX_CFG="${HOME}/.codex/config.toml"
if [[ -f "${CODEX_CFG}" ]]; then
  if grep -Eq '^[[:space:]]*sandbox_mode[[:space:]]*=[[:space:]]*["'\''](workspace-write|danger-full-access)["'\'']' "${CODEX_CFG}"; then
    echo "[OK] 已在 ${CODEX_CFG} 中检测到可写沙箱配置。"
  else
    echo "[提示] 若后续需要委托 Codex 写代码，请确认 ${CODEX_CFG} 已配置非交互可写沙箱（例如 sandbox_mode = \"workspace-write\"）；纯只读参谋和 --review 不受影响。"
  fi
else
  echo "[提示] 未找到 ${CODEX_CFG}，使用前请确认 Codex CLI 已登录；如需委托写代码，请配置 sandbox_mode = \"workspace-write\"。"
fi

case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    echo "[提示] ${BIN_DIR} 当前不在 PATH 中；Antigravity 通过完整路径调用不受影响，如需在终端直接输入 codex-run，可将其加入 PATH。"
    ;;
esac

echo ""
echo "验证安装：~/.local/bin/codex-run --help"
echo "在 Antigravity 中说「用 codex-collab 和 Codex 协作做这个功能」即可开始。"
