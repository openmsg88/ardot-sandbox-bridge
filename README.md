# ardot-sandbox-bridge

**Ardot 沙箱桥** —— 让云端沙箱中的 AI Agent 直接调用腾讯设计 Ardot（官方云端 MCP），完成 OAuth 授权闭环并产出**分层可编辑设计稿**。

> 2026-12-27 实测跑通：手机 App + 云端沙箱会话，授权后 `ardot-remote` Connected，产出 1080×1620 海报（17 个可编辑分层节点）。

## 解决什么问题

Ardot 官方云端 MCP（`https://ardot.tencent.com/mcp`）的 OAuth 回调地址是沙箱回环（`http://127.0.0.1:<动态端口>/mcp/oauth/callback`）。在手机 App / 远程会话场景下，浏览器把授权码发向**用户设备本机**的 127.0.0.1，沙箱宿主永远收不到，授权闭环失败。

本技能的破解方式：**把用户浏览器地址栏里的回调串取回来，原样回放给沙箱宿主**，宿主用内存中的 PKCE `codeVerifier` 自动换 Token 并重连 Ardot。全程 Token 只存在于宿主侧。

## 安装（Agent Skill）

```bash
# 复制到你的 Agent 技能目录（CodeBuddy / WorkBuddy 系 Agent 为 ~/.codebuddy/skills/）
cp -r ardot-sandbox-bridge ~/.codebuddy/skills/
```

前置条件：沙箱 `.mcp.json` 中保留

```json
"ardot-remote": { "type": "http", "url": "https://ardot.tencent.com/mcp" }
```

## 使用

### 辅助脚本（四子命令）

```bash
bash scripts/ardot_bridge.sh status                       # 自动探测宿主动态端口 + 查授权状态
bash scripts/ardot_bridge.sh authorize                    # 拉官方 PKCE 授权链接（公开一次性参数，可交给用户点）
bash scripts/ardot_bridge.sh replay '<回调URL>'            # 回放回调换 Token（自动校验 127.0.0.1 回调、不回显参数）
bash scripts/ardot_bridge.sh wait 60                      # 轮询等待 connected
```

### 标准流程（7 步）

1. `status` 探测宿主端口（**会随宿主重启变化**，实测 42897→35509，勿写死）；
2. `authorize` 拉授权链接；
3. 用户在**系统浏览器**打开链接点「同意授权」（手机端必须「…」→「在浏览器中打开」跳出微信，微信内置浏览器会劫持 OAuth）；
4. 浏览器跳到 `127.0.0.1:<端口>/mcp/oauth/callback?code=…&state=…`（页面打不开属正常），用户复制地址栏整串发回；
5. `replay '<回调串>'` 回放给宿主 → 自动换 Token → 重连；
6. `status` 核验 `connected`，Agent 工具列表挂上 `mcp__ardot-remote__*`；
7. 清理临时文件（脚本自动完成）。

### 出图（连通后）

```text
create_design {fileName}                    → fileId；设计稿 URL = https://ardot.tencent.com/file/<fileId>
fetch_guidelines {topic:"posters"}          → 先读版式规范
batch_edit {fileUrl, operations}            → I(parent,{...}) 建节点、U("id",{...}) 改节点
batch_read {fileUrl, operations}            → FetchEditorState / GetAvailableFonts / Search / CaptureLayout
capture_screenshot {fileUrl, nodeIds}       → 截图下载核验
```

设计要点：中文字体 `Noto Sans SC`；海报字号底线 28px；配色 4 色以内；两行主标题注意文本框间距；用 `CaptureLayout(problemsOnly:true)` 终审防重叠。

## 凭据与安全边界（硬规则）

- 授权链接、`code`、`state` 均为**一次性**公开/防 CSRF 串，由用户本人点「同意授权」产生；
- 脚本只把回调 URL 回放到沙箱本地端点，**不读取、不存储、不打印任何 Token**；临时结果文件用后即删；
- `replay` 强校验回调串必须为 `127.0.0.1:*/mcp/oauth/callback`，外部地址直接拒绝；
- 不把授权码 / Token / Cookie / 密码写进任何笔记、回执、邮件或知识库。

## 判错速查

| 现象 | 根因 | 处置 |
|---|---|---|
| `/mcp` 只出「暂无插件、技能」 | 手机 App 无 MCP 管理面板 | 走本技能回放闭环 |
| 授权页只登录、不跳回调 | 宿主重启换端口，旧 state/PKCE 清空 | 重探端口、重拉新链接 |
| 发来 `drive/callback?provider=wechat_open_platform` | 微信扫码登录回执，非 OAuth 回调 | 弃用，认准 `code=` + 当前 `state` |
| 一直在微信里打开 | 微信内置浏览器劫持 OAuth | 跳出微信用系统浏览器 |
| 回放后仍 unauthorized | 回调串缺参数或 state 不匹配 | 重新复制完整地址栏串 |
| 授权链接 401/打不开 | 链接过期或宿主重启 | 重拉新链接 |

## 适用范围

- CodeBuddy Code / WorkBuddy 等 CodeBuddy 系 Agent 的云端沙箱会话（宿主暴露 `/internal/mcp/*` 端点的形态）；
- 桌面端官方「腾讯设计 Ardot」连接器与本桥接链路**相互独立**，可并存；
- 适配其他 Agent 时，重点复用「回调回放」思路与本仓库的判错表。

## 仓库内容

```
ardot-sandbox-bridge/
├── SKILL.md                 # Agent 技能主体（触发词、流程、判错表、工具用法、设计规范）
├── README.md                # 本文件
└── scripts/
    └── ardot_bridge.sh      # 四子命令辅助脚本（status / authorize / replay / wait）
```

---

*本仓库为方法论与脚本沉淀，不含任何凭据。账号授权与云端设计资产权限由用户本人确认后放行；不构成投资或法律建议。*
