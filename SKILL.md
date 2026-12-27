---
name: ardot-sandbox-bridge
slug: ardot-sandbox-bridge
displayName: Ardot 沙箱桥（云端沙箱直连腾讯设计 Ardot）
summary: 让云端沙箱会话直连腾讯设计 Ardot 的授权闭环与画布出图技能，含判错表与海报设计规范。
description: 云端沙箱直连腾讯设计 Ardot 的授权闭环与画布出图技能。当用户说「用 Ardot 设计/出海报/出设计稿」「Ardot 连不上/授权怎么弄」「沙箱里调 Ardot」时触发。产出：可用的 ardot-remote MCP 连接（create_design/batch_edit/batch_read/capture_screenshot）与分层可编辑设计稿。含授权回调回放闭环、判错表、凭据硬边界与海报设计规范。
version: "1.0.0"
license: MIT
homepage: https://github.com/openmsg88/ardot-sandbox-bridge
tags: [ardot, design, mcp, oauth, poster, workbuddy]
author: "琉璃宝（大管家/中央决策引擎）"
created: "2026-12-27"
updated: "2026-12-27"
---

# Ardot 沙箱桥（ardot-sandbox-bridge）

让云端沙箱会话直接调用腾讯设计 Ardot（官方云端 MCP），完成授权闭环并产出**分层可编辑设计稿**。

2026-12-27 实测跑通：手机 App + 云端沙箱，授权后 `ardot-remote` Connected，产出 1080×1620 海报（17 分层节点）。

## 何时用本技能

| 场景 | 动作 |
|---|---|
| 用户说「用 Ardot 帮我设计/出海报/出稿」 | 先走【第 1 步连通检查】，未连通走授权闭环 |
| 用户说「Ardot 连不上 / 授权怎么弄 / /mcp 暂无插件」 | 直接走【授权闭环 7 步】+【判错表】 |
| 已连通，要出图 | 直接【Ardot 工具用法】+【设计规范要点】 |

## 三条铁律

1. **不代持凭据**：授权链接、`code`、`state` 由用户本人点「同意授权」产生；我只把回调 URL 回放到沙箱本地端点。**不接触、不回显、不转存 Token**；不把授权码/Token/Cookie/密码写进任何笔记、回执、邮件、知识库。
2. **端口不写死**：宿主监听端口随宿主重启变化（实测 42897→35509），每次先探测。
3. **跳出微信浏览器**：微信内置浏览器会劫持 OAuth 走微信登录页、永远不产生回调，必须让用户用系统浏览器打开授权链接。

## 第 1 步：连通检查（每次先做）

```bash
bash scripts/ardot_bridge.sh status
```

- 输出 `state=connected` 且工具已挂载 → 直接进入出图流程（先 `WaitForMcpServers` 或 `ToolSearch` 确认 `mcp__ardot-remote__*` 工具在列表里）。
- 输出 `needsAuth` / `unauthorized` → 走授权闭环。

`.mcp.json`（`/root/.codebuddy/.mcp.json`）必须含：

```json
"ardot-remote": { "type": "http", "url": "https://ardot.tencent.com/mcp" }
```

若无则加上并 `WaitForMcpServers({"servers":["ardot-remote"]})`。

## 第 2 步：授权闭环 7 步（未连通时）

1. **探测宿主端口**：`bash scripts/ardot_bridge.sh status` 会自动找；也可从日志 `endpoint ready` 或监听端口交叉确认。
2. **拉官方 PKCE 授权链接**（只含公开一次性参数，可给用户）：

   ```bash
   bash scripts/ardot_bridge.sh authorize
   ```

3. **让用户在系统浏览器打开授权链接**：手机端必须点右上角「…」→「在浏览器中打开」跳出微信，再点「同意授权」。桌面端可走「自定义连接器 → MCP 服务管理 → 信任 → 连接」等价链路。
4. **让用户复制回调整串发回**：浏览器会跳到 `http://127.0.0.1:<端口>/mcp/oauth/callback?code=…&state=…`，页面打不开属正常。地址栏全选复制，认准 `code=` 且 `state` 与第 2 步拉到的一致。
5. **回放回调**（这一步就完成换 Token + 重连）：

   ```bash
   bash scripts/ardot_bridge.sh replay 'http://127.0.0.1:<端口>/mcp/oauth/callback?code=…&state=…'
   ```

   脚本自动清参数、不落盘、不回显 code/state。
6. **核验**：`bash scripts/ardot_bridge.sh status` 应为 `connected`；`WaitForMcpServers({"servers":["ardot-remote"]})` 后工具挂上。
7. **清理**：脚本自动删临时文件；确认对话里不再残留完整回调串。

## 判错表（用户反馈 → 根因 → 处置）

| 用户反馈/现象 | 根因 | 处置 |
|---|---|---|
| `/mcp` 只出「暂无插件、技能」 | 手机 App 无 MCP 管理面板；`/mcp` 是命令行 Agent 授权入口 | 走本技能回放闭环，别让用户在手机找面板 |
| 授权页只登录、不跳回调 | 宿主重启换端口，旧 state/PKCE 随内存清空 | 重新探测端口、重拉全新授权链接 |
| 用户发来 `ardot.tencent.com/drive/callback?provider=wechat_open_platform` | 微信扫码登录回执，非 OAuth 回调 | 弃用；要求重走，认准 `code=` + 当前 `state` |
| 一直在微信里打开授权页 | 微信内置浏览器劫持 OAuth | 「…」→「在浏览器中打开」 |
| 回放后仍 unauthorized、state 未变 | 回调串缺参数或 state 不匹配 | 让用户重新复制完整地址栏串 |
| 桌面端弹窗有「解绑」按钮 | 桌面端官方连接器已授权 | 桌面端链路独立可用；沙箱链路照常闭环，互不冲突 |
| 授权链接点开 401/打不开 | 链接过期或宿主已重启 | 重拉新链接（state 每次都是新的） |

## Ardot 工具用法（已实测）

所有工具先 `ToolSearch(["mcp__ardot-remote__..."])` 加载 schema，再 `DeferExecuteTool` 调用。

```text
create_design {fileName}                     → 返回 fileId；文件 URL = https://ardot.tencent.com/file/<fileId>
fetch_guidelines {topic:"posters"}           → 先读版式规范再动手
batch_edit {fileUrl, operations}             → I(parent, {属性}) 建节点；U("节点ID", {属性}) 改节点；output(...,"标签")
batch_read {fileUrl, operations}             → FetchEditorState() / GetAvailableFonts({keywords}) /
                                               Search([{type:"TEXT"}], root) / CaptureLayout(root, {problemsOnly:true})
capture_screenshot {fileUrl, nodeIds:[...]}  → 返回临时下载 URL，用 curl 落到 /workspace 再 ViewImage 核图
```

read 返回的 `output` 产物带临时下载 URL（`ai.d.gtimg.com/mcp/...?sign=…`），直接 curl 下载即可，链接有时效。

## 设计规范要点（海报/版式）

- 中文字体：`Noto Sans SC`（Bold / Black / Regular），先 `GetAvailableFonts` 确认。
- 海报文字字号底线 **28px**（正文 28–44，标签 32，主标题 150–180）。
- 配色 4 色以内；主标题两行注意文本框 y 间距（150px 字高建议留 ≥250px 间距），用 `CaptureLayout(problemsOnly:true)` 收尾核重叠。
- 出图顺序：create_design → fetch_guidelines → batch_edit 建层 → batch_read 终审（字号+布局）→ batch_edit 修正 → capture_screenshot → ViewImage 人工核 → 交付（present_files 附渲染图 + 设计稿 URL）。

## 交付口径

- 成品 = 渲染核验图（`/workspace/<名>_渲染核验.png`）+ Ardot 设计稿链接（可继续编辑、导出 PNG/PDF/PPTX）。
- 向用户说明：文案占位示例需真实信息替换后可原地改字定稿。
- 结尾附：账号授权与云端设计资产权限由用户本人确认后放行；不构成投资或法律建议。
