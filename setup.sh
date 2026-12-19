#!/usr/bin/env bash
set -u

SUB_URL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --sub) SUB_URL="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo ""
echo -e "${BLUE}==================================================${NC}"
echo -e "${BLUE}  GoNet · macOS AI 工作站一键初始化与连通自检${NC}"
echo -e "${BLUE}==================================================${NC}"
echo ""

OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"
if [[ "$OS_NAME" != "Darwin" ]]; then
  echo -e "${RED}[错误] 当前脚本仅适用于 macOS，检测到系统: $OS_NAME${NC}"
  exit 1
fi
echo -e "${GREEN}[1/5] 系统环境${NC}: macOS ($ARCH_NAME)"

# 2. Check Node.js & npm
echo ""
echo -e "${BLUE}[2/5] 检查 Node.js 与 npm 环境...${NC}"
if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
  echo -e "  ${GREEN}✓${NC} Node.js $(node -v) / npm $(npm -v)"
else
  echo -e "  ${YELLOW}! 未检测到 Node.js${NC}"
  if command -v brew >/dev/null 2>&1; then
    echo "  正在通过 Homebrew 安装 Node.js..."
    HOMEBREW_API_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api" \
    HOMEBREW_BOTTLE_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles" \
    brew install node || true
  else
    echo -e "  ${YELLOW}请先安装 Node.js（国内镜像直连下载）:${NC}"
    echo "  https://npmmirror.com/mirrors/node/latest-v22.x/"
    echo "  安装完成后重新运行本脚本即可。"
  fi
fi

# 3. Detect / Install proxy client & local proxy port (macOS scutil first, then common ports)
echo ""
echo -e "${BLUE}[3/5] 检测代理客户端与本地代理端口...${NC}"
INSTALLED_APP=""
for app in "Clash Verge.app" "Hiddify.app" "v2rayN.app" "Shadowrocket.app" "ClashX.app" "Surge.app"; do
  if [[ -d "/Applications/$app" ]]; then
    INSTALLED_APP="$app"
    break
  fi
done

DETECTED_PORT=""
if command -v scutil >/dev/null 2>&1; then
  SC_PROXY="$(scutil --proxy 2>/dev/null || true)"
  if echo "$SC_PROXY" | grep -q "HTTPEnable : 1"; then
    DETECTED_PORT="$(echo "$SC_PROXY" | awk '/HTTPPort :/{print $3; exit}')"
  elif echo "$SC_PROXY" | grep -q "HTTPSEnable : 1"; then
    DETECTED_PORT="$(echo "$SC_PROXY" | awk '/HTTPSPort :/{print $3; exit}')"
  fi
fi

if [[ -z "$DETECTED_PORT" ]]; then
  for p in 7897 7890 7891 1087 1086 10808 10809 6152 8889; do
    if nc -z 127.0.0.1 "$p" >/dev/null 2>&1; then
      DETECTED_PORT="$p"
      break
    fi
  done
fi

ZSHRC="$HOME/.zshrc"
touch "$ZSHRC"
if [[ -n "$DETECTED_PORT" ]]; then
  echo -e "  ${GREEN}✓${NC} 检测到本地代理端口: 127.0.0.1:${DETECTED_PORT}"
  export HTTP_PROXY="http://127.0.0.1:${DETECTED_PORT}"
  export HTTPS_PROXY="http://127.0.0.1:${DETECTED_PORT}"
  export http_proxy="http://127.0.0.1:${DETECTED_PORT}"
  export https_proxy="http://127.0.0.1:${DETECTED_PORT}"
elif [[ -n "$INSTALLED_APP" ]]; then
  echo -e "  ${YELLOW}! 已安装代理客户端 ($INSTALLED_APP)，但尚未开启代理端口（如已开启 TUN 模式可忽略）${NC}"
else
  if [[ "$ARCH_NAME" == "arm64" ]]; then
    DMG_NAME="Clash.Verge_aarch64.dmg"
    GH_DMG="Clash.Verge_2.6.0_aarch64.dmg"
  else
    DMG_NAME="Clash.Verge_x64.dmg"
    GH_DMG="Clash.Verge_2.6.0_x64.dmg"
  fi
  echo -e "  ${YELLOW}! 当前尚未安装代理客户端，正在下载 Clash Verge Rev (${DMG_NAME})，请稍候...${NC}"
  TMP_DMG="/tmp/ClashVerge-GoNet.dmg"
  MNT_DIR="/tmp/clash-verge-mnt"
  rm -f "$TMP_DMG"
  DL_OK=0
  for DMG_URL in \
    "https://gh-proxy.com/https://github.com/clash-verge-rev/clash-verge-rev/releases/download/v2.6.0/${GH_DMG}" \
    "https://v6.gh-proxy.com/https://github.com/clash-verge-rev/clash-verge-rev/releases/download/v2.6.0/${GH_DMG}" \
    "https://go.1001058.xyz:8443/dl/${DMG_NAME}" \
    "https://gonet.1001058.xyz/downloads/${DMG_NAME}"; do
    echo "  尝试下载源: $DMG_URL"
    if [[ "$DMG_URL" == *"go.1001058.xyz"* ]]; then
      CURL_OPTS=(--max-time 360)
    else
      CURL_OPTS=(--speed-limit 200000 --speed-time 10 --max-time 60)
    fi
    if curl -fL "${CURL_OPTS[@]}" "$DMG_URL" -o "$TMP_DMG" && [[ $(wc -c < "$TMP_DMG" 2>/dev/null || echo 0) -gt 20000000 ]]; then
      DL_OK=1
      break
    fi
    rm -f "$TMP_DMG"
  done

  if [[ "$DL_OK" -eq 1 ]]; then
    mkdir -p "$MNT_DIR"
    if hdiutil attach "$TMP_DMG" -mountpoint "$MNT_DIR" -nobrowse -quiet; then
      if [[ -d "$MNT_DIR/Clash Verge.app" ]]; then
        rm -rf "/Applications/Clash Verge.app"
        cp -R "$MNT_DIR/Clash Verge.app" "/Applications/"
        xattr -dr com.apple.quarantine "/Applications/Clash Verge.app" >/dev/null 2>&1 || true
        INSTALLED_APP="Clash Verge.app"
        echo -e "  ${GREEN}✓${NC} 已自动安装 Clash Verge.app 到 /Applications/"
        open -a "Clash Verge" >/dev/null 2>&1 || true
        echo -e "  ${GREEN}✓${NC} 已启动 Clash Verge！请登录控制台导入订阅并开启「系统代理」或「TUN 模式」："
        echo "    https://go.1001058.xyz:8443"
      fi
      hdiutil detach "$MNT_DIR" -quiet >/dev/null 2>&1 || true
    else
      echo -e "  ${YELLOW}! 挂载安装包失败，可手动打开: $TMP_DMG${NC}"
    fi
    rm -rf "$MNT_DIR" "$TMP_DMG" >/dev/null 2>&1 || true
  else
    echo -e "  ${YELLOW}! 下载安装包超时，可访问网页手动下载: https://gonet.1001058.xyz/#clients${NC}"
  fi
fi

# Auto-import GoNet subscription URL into Clash Verge if provided
if [[ -z "$SUB_URL" && -z "$DETECTED_PORT" && -r /dev/tty ]]; then
  echo ""
  read -r -p "  如有 GoNet 订阅链接可粘贴在此一键导入（直接回车跳过）: " SUB_URL </dev/tty || true
fi
if [[ -n "$SUB_URL" ]]; then
  ENCODED_SUB="$(python3 -c "import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=''))" "$SUB_URL" 2>/dev/null || echo "$SUB_URL")"
  open "clash://install-config?url=${ENCODED_SUB}&name=GoNet" >/dev/null 2>&1 || true
  echo -e "  ${GREEN}✓${NC} 已唤起 Clash Verge 导入订阅 (GoNet)，请在客户端内开启「系统代理」或「TUN 模式」"
  sleep 3
fi

PROXY_PORT_SAVE="${DETECTED_PORT:-7897}"
if ! grep -q "# >>> GoNet proxy helper >>>" "$ZSHRC" 2>/dev/null; then
  cat >> "$ZSHRC" <<EOF

# >>> GoNet proxy helper >>>
proxy_on() {
  local port="\${1:-${PROXY_PORT_SAVE}}"
  export HTTP_PROXY="http://127.0.0.1:\$port"
  export HTTPS_PROXY="http://127.0.0.1:\$port"
  export http_proxy="http://127.0.0.1:\$port"
  export https_proxy="http://127.0.0.1:\$port"
  echo "终端代理已开启 (127.0.0.1:\$port)"
}
proxy_off() {
  unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
  echo "终端代理已关闭"
}
# <<< GoNet proxy helper <<<
EOF
  echo -e "  ${GREEN}✓${NC} 已写入 proxy_on / proxy_off 快捷命令到 ~/.zshrc"
else
  echo -e "  ${GREEN}✓${NC} ~/.zshrc 已包含 GoNet 代理快捷命令"
fi

# 4. Select & Install AI Clients (Desktop Apps by default: ChatGPT, Claude, Antigravity)
echo ""
echo -e "${BLUE}[4/5] 选择并安装 AI 客户端（直接回车默认安装全部桌面端）...${NC}"
echo "  [1] ChatGPT 桌面端 (OpenAI / Codex)"
echo "  [2] Claude 桌面端 (Anthropic)"
echo "  [3] Antigravity (AGY) 桌面端 (Google)"
echo "  [4] 开发者命令行 CLI (Codex CLI + Claude Code CLI)"
echo "  [0] 暂不安装，直接进行连通性检测"

CLIENT_CHOICE=""
if [[ -r /dev/tty ]]; then
  read -r -p "  请输入编号（可多选如 1 2 3 4，直接回车默认 1 2 3 桌面端）: " CLIENT_CHOICE </dev/tty || true
fi
if [[ -z "${CLIENT_CHOICE// /}" ]]; then
  CLIENT_CHOICE="1 2 3"
fi

NPM_REG="https://registry.npmmirror.com"
install_cli() {
  local pkg="$1"
  local bin="$2"
  local label="$3"
  if command -v "$bin" >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} $label 已安装 ($(command -v "$bin"))"
  elif command -v npm >/dev/null 2>&1; then
    echo "  正在通过国内镜像安装 $label ($pkg)..."
    if npm install -g "$pkg" --registry="$NPM_REG" >/dev/null 2>&1; then
      echo -e "  ${GREEN}✓${NC} $label 安装成功"
    else
      echo -e "  ${YELLOW}! $label 全局安装可能需要权限，可手动执行:${NC}"
      echo "    sudo npm install -g $pkg --registry=$NPM_REG"
    fi
  else
    echo -e "  ${YELLOW}! 跳过 $label（需先安装 Node.js）${NC}"
  fi
}

install_dmg_app() {
  local app_name="$1"
  local dmg_url="$2"
  local tmp_dmg="$3"
  local mnt_dir="$4"
  rm -f "$tmp_dmg"
  if curl -fL --max-time 240 "$dmg_url" -o "$tmp_dmg"; then
    mkdir -p "$mnt_dir"
    if hdiutil attach "$tmp_dmg" -mountpoint "$mnt_dir" -nobrowse -quiet; then
      if [[ -d "$mnt_dir/${app_name}" ]]; then
        rm -rf "/Applications/${app_name}"
        cp -R "$mnt_dir/${app_name}" "/Applications/"
        xattr -dr com.apple.quarantine "/Applications/${app_name}" >/dev/null 2>&1 || true
        echo -e "  ${GREEN}✓${NC} ${app_name} 已安装到 /Applications/"
      else
        echo -e "  ${YELLOW}! 未在镜像内找到 ${app_name}，可手动打开: $tmp_dmg${NC}"
      fi
      hdiutil detach "$mnt_dir" -quiet >/dev/null 2>&1 || true
    else
      echo -e "  ${YELLOW}! 挂载 ${app_name} 安装包失败，可手动打开: $tmp_dmg${NC}"
    fi
    rm -rf "$mnt_dir" "$tmp_dmg" >/dev/null 2>&1 || true
    return 0
  fi
  rm -f "$tmp_dmg"
  return 1
}

install_chatgpt_desktop() {
  if [[ -d "/Applications/ChatGPT.app" ]]; then
    echo -e "  ${GREEN}✓${NC} ChatGPT.app 桌面端已安装"
    return
  fi
  echo "  正在下载 ChatGPT 桌面端..."
  if ! install_dmg_app "ChatGPT.app" "https://persistent.oaistatic.com/sidekick/public/ChatGPT_Desktop_public_latest.dmg" "/tmp/ChatGPT-GoNet.dmg" "/tmp/chatgpt-mnt"; then
    echo -e "  ${YELLOW}! ChatGPT 桌面端下载失败（需代理已连通），可访问: https://chatgpt.com/download${NC}"
  fi
}

install_claude_desktop() {
  if [[ -d "/Applications/Claude.app" ]]; then
    echo -e "  ${GREEN}✓${NC} Claude.app 桌面端已安装"
    return
  fi
  if command -v brew >/dev/null 2>&1; then
    echo "  正在通过 Homebrew 安装 Claude 桌面端..."
    if brew install --cask claude >/dev/null 2>&1 && [[ -d "/Applications/Claude.app" ]]; then
      echo -e "  ${GREEN}✓${NC} Claude.app 已安装到 /Applications/"
      return
    fi
  fi
  echo -e "  ${YELLOW}! Claude 桌面端受官网人机验证保护，正在为你打开官方下载页...${NC}"
  open "https://claude.ai/download" >/dev/null 2>&1 || true
  echo "    官网下载地址: https://claude.ai/download"
}

install_agy() {
  if [[ -d "/Applications/Antigravity.app" ]] || command -v agy >/dev/null 2>&1; then
    echo -e "  ${GREEN}✓${NC} Antigravity (AGY) 已安装"
    return
  fi
  echo "  正在检查 Antigravity (AGY) 下载通道..."
  local dl_page agy_url
  dl_page="$(curl -fsSL --max-time 8 "https://antigravity.google/download" 2>/dev/null || true)"
  if [[ "$ARCH_NAME" == "arm64" ]]; then
    agy_url="$(echo "$dl_page" | grep -Eo 'https://storage\.googleapis\.com/[^"'\'' ]+darwin-arm/Antigravity\.dmg' | head -n 1 || true)"
    [[ -z "$agy_url" ]] && agy_url="https://storage.googleapis.com/antigravity-public/antigravity-hub/2.41.1-6030960702128128/darwin-arm/Antigravity.dmg"
  else
    agy_url="$(echo "$dl_page" | grep -Eo 'https://storage\.googleapis\.com/[^"'\'' ]+darwin-x64/Antigravity\.dmg' | head -n 1 || true)"
    [[ -z "$agy_url" ]] && agy_url="https://storage.googleapis.com/antigravity-public/antigravity-hub/2.41.1-6030960702128128/darwin-x64/Antigravity.dmg"
  fi

  if [[ -z "$dl_page" ]]; then
    echo -e "  ${YELLOW}! Antigravity 安装包需在代理/TUN 模式下下载：${NC}"
    echo "    请先在 Clash Verge 中导入 GoNet 订阅并开启「TUN 模式」，然后重新运行本脚本选择 [3] 即可自动安装。"
    echo "    官网下载地址: https://antigravity.google/download"
    return
  fi

  echo "  正在下载 Antigravity (AGY) 桌面端..."
  if ! install_dmg_app "Antigravity.app" "$agy_url" "/tmp/Antigravity-GoNet.dmg" "/tmp/agy-mnt"; then
    echo -e "  ${YELLOW}! Antigravity 下载超时，请确认代理稳定后访问: https://antigravity.google/download${NC}"
  fi
}

if [[ "$CLIENT_CHOICE" != "0" ]]; then
  [[ "$CLIENT_CHOICE" == *1* ]] && install_chatgpt_desktop
  [[ "$CLIENT_CHOICE" == *2* ]] && install_claude_desktop
  [[ "$CLIENT_CHOICE" == *3* ]] && install_agy
  if [[ "$CLIENT_CHOICE" == *4* ]]; then
    install_cli "@openai/codex" "codex" "OpenAI Codex CLI"
    install_cli "@anthropic-ai/claude-code" "claude" "Claude Code CLI"
  fi
fi

# 5. Connectivity test
echo ""
echo -e "${BLUE}[5/5] 正在测试三大 AI 平台接口连通性...${NC}"
FAIL_COUNT=0

check_endpoint() {
  local name="$1"
  local url="$2"
  local code
  code="$(curl -sI --max-time 6 -o /dev/null -w "%{http_code}" "$url" 2>/dev/null)"
  code="${code//[^0-9]/}"
  if [[ -n "$code" && "$code" != "000" ]]; then
    echo -e "  ${GREEN}[PASS]${NC} $name ($url) -> HTTP $code"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo -e "  ${RED}[FAIL]${NC} $name ($url) -> 无法连通（请确认已导入 GoNet 订阅并开启代理 / TUN 模式）"
  fi
}

check_endpoint "OpenAI (Codex)" "https://api.openai.com"
check_endpoint "Anthropic (Claude)" "https://api.anthropic.com"
check_endpoint "Google AI (AGY)" "https://generativelanguage.googleapis.com"

echo ""
echo -e "${BLUE}==================================================${NC}"
if [[ "$FAIL_COUNT" -eq 0 ]]; then
  echo -e "  ${GREEN}✓ 全部 3 项连通性测试通过！${NC}可直接运行:"
  echo "    source ~/.zshrc && proxy_on"
  echo "    codex   或   claude"
elif [[ -n "$DETECTED_PORT" ]]; then
  echo -e "  ${YELLOW}! 已检测到本地代理端口 127.0.0.1:${DETECTED_PORT}，但仍有 ${FAIL_COUNT} 项未连通。${NC}"
  echo "    常见原因：Clash Verge 尚未导入 GoNet 订阅、未开启「系统代理/TUN 模式」，"
  echo "    或当前节点未切换为可用线路。请在客户端检查后重新运行本脚本复测。"
else
  echo -e "  ${YELLOW}! 有 ${FAIL_COUNT} 项未连通。${NC}请先启动代理客户端并导入 GoNet 订阅"
  echo "  （或开启 TUN 增强模式）后，重新运行本脚本复测。"
fi
echo -e "${BLUE}==================================================${NC}"
echo ""
