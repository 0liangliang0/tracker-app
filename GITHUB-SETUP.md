# GitHub 上传与云端开奖监控配置指南

本项目已备好全套 GitHub Actions 自动化文件，连接 GitHub 后推送即可启用「定时抓开奖并推送」。

## 一、推送到 GitHub（连接器不可用时的替代方案：Personal Access Token）

当前会话的 GitHub 连接器无法挂载，改用你自己的 Token 即可完成上传，已验证 git 与 API 通路正常。

### 获取 Token（约 1 分钟）

1. 打开 https://github.com/settings/tokens → **Generate new token (classic)**。
2. Note 随意填（如 `tracker-upload`），Expiration 建议 90 天。
3. 勾选权限：**`repo`**（完整仓库权限，含下面全部子项）。
4. 点 Generate token，**复制那串 `ghp_` 开头的字符串**（只显示一次）。
5. 把 Token 和你的 GitHub 用户名发给我，我立即执行推送。

> 安全：Token 只通过环境变量传递，不写入仓库、不打印到日志，推送后会从 git 远程地址中移除。

### 我会执行的推送命令

已封装为 `scripts/push_to_github.sh`：自动创建仓库（默认私有）、提交、推送、清理 Token。你也可以在自己的 Mac/Linux 上手动执行：

```bash
GITHUB_TOKEN=你的Token GITHUB_USER=你的用户名 REPO=tracker-app VISIBILITY=private \
  bash scripts/push_to_github.sh
```

如需公开仓库把 `VISIBILITY=public`。若你已经能通过 CodeBuddy 连接器授权，我会改用连接器方式，无需 Token。

## 二、自动化工作原理

| 文件 | 作用 |
| --- | --- |
| `.github/workflows/lottery-monitor.yml` | 每 10 分钟（UTC）定时运行一次，也可手动触发 |
| `scripts/lottery_monitor.py` | 抓取 6 个彩种最新开奖 → 对比上次期号 → 发现新一期就推送 → 更新状态 |
| `state/lottery-state.json` | 记录每个彩种上次已推送的期号，由 workflow 提交回仓库，避免重复推送 |

**关键设计**：
- **首次运行只记录当前期、不推送历史开奖**，从下一期开始推送，避免刚配置好就被历史消息刷屏。
- 状态回写仓库实现跨次运行持久化；`git diff` 无变化时不提交，避免无意义 commit。
- 推送渠道可同时配置多个，哪个填了就用哪个；没填任何渠道也能正常运行（仅在日志里记录发现的新开奖）。
- 6 个彩种：双色球、超级大乐透、福彩3D、七乐彩、快乐8、排列3。单个彩种抓取失败不影响其他彩种。

## 三、配置推送渠道（GitHub Secrets）

进入仓库 **Settings → Secrets and variables → Actions → New repository secret**，按需添加：

### 方式 A：Server酱（微信推送，国内最推荐）

1. 打开 https://sct.ftqq.com ，用微信扫码登录，复制你的 `SendKey`。
2. 新建 Secret：
   - 名称：`SERVERCHAN_SCKEY`
   - 值：你的 SendKey（形如 `SCTxxxxx`）

### 方式 B：Telegram 机器人

1. 在 Telegram 找 @BotFather 发送 `/newbot` 创建机器人，拿到 Token。
2. 获取你的 Chat ID（可关注 @userinfobot）。
3. 新建两个 Secret：
   - `TELEGRAM_BOT_TOKEN` = 机器人 Token
   - `TELEGRAM_CHAT_ID` = 你的 Chat ID

### 方式 C：邮件（SMTP）

| Secret 名称 | 说明 | 示例 |
| --- | --- | --- |
| `SMTP_HOST` | SMTP 服务器 | `smtp.qq.com` |
| `SMTP_PORT` | 端口（默认 465） | `465` |
| `SMTP_USER` | 发件邮箱 | `you@qq.com` |
| `SMTP_PASS` | 授权码（非登录密码） | `xxxxxxxx` |
| `MAIL_TO` | 收件邮箱 | `you@qq.com` |

### 方式 D：企业微信群机器人

- `WECHAT_WORK_WEBHOOK` = 群机器人的 Webhook 完整地址

### 可选：只监控部分彩种

在 **Settings → Secrets and variables → Actions → Variables** 新建变量：
- 名称：`ONLY_WATCH`
- 值：逗号分隔的彩种代码，如 `ssq,dlt`（留空则监控全部 6 个）

彩种代码：`ssq` 双色球 / `dlt` 大乐透 / `3d` 福彩3D / `qlc` 七乐彩 / `kl8` 快乐8 / `pl3` 排列3

## 四、验证与手动触发

1. Secrets 配好后，进入仓库 **Actions** 标签页。
2. 左侧选择「彩票开奖监控」，点击 **Run workflow** 手动运行一次。
3. 首次运行日志会显示「初始化，记录最新期（不推送历史）」——这是正常的。
4. 想立即测试推送：把 `state/lottery-state.json` 里某个彩种的 `issue` 改成一个旧期号并提交，再次手动运行，就会触发一次推送。测试完记得改回或让它自动更新。

> 提示：GitHub 对公开仓库的 Actions 免费，私有仓库也有每月免费额度。每 10 分钟一次的定时任务完全在免费范围内。GH Actions 的 cron 在高负载时可能延迟几分钟，属正常现象。

## 五、云端编译未签名 IPA（build-ipa.yml）

本机是 Linux，没有 Swift/Xcode，无法直接编译 iOS 安装包。因此配套了云端编译工作流：

- 文件：`.github/workflows/build-ipa.yml`
- 原理：用 GitHub 的 macOS 云主机（自带 Xcode）编译项目，ad-hoc 签名后导出未签名 IPA，作为 Actions 构建产物提供下载。
- 触发：在仓库 **Actions → 编译未签名 IPA → Run workflow** 手动运行；或打 `v*` 的 tag 自动触发。
- 下载：运行完成后，进入该次运行页面，底部 **Artifacts** 里下载 `TrackerApp-unsigned-ipa`（zip 包，内含 `.ipa`）。

### 安装到 iPhone

未签名 IPA 不能直接双击安装，需侧载工具：

- **AltStore / AltPalette**：电脑端安装 AltServer，用 Apple ID 给 App 签名后侧载（免费 Apple ID 即可，7 天有效需重签）。
- **Sideloadly**：电脑端连接手机，拖入 IPA，填 Apple ID 签名安装。
- 企业签名/超级签名服务：第三方付费渠道，可长期安装。

### 当前状态与排查

实测触发两次，Job 均在 1 秒内被取消、runner 未分配、无 step 执行，属**账号级 Actions 限制**（非编译错误）。常见原因与处理：

1. **Actions 额度不足**：免费账户私有仓库每月有分钟额度，用尽后 Job 会被立即取消。到 Settings → Billing & plans 查看 Actions 用量；把仓库改为 Public 可获无限免费额度（公开仓库 Actions 免费不限量）。
2. **新账号/风控限制**：部分新号或异常登录环境会临时禁用 Actions，表现为秒级取消。等待 24 小时或完成账号验证后重试。
3. **Actions 未启用**：Settings → Actions → General，确认「Allow all actions and reusable workflows」已勾选。
4. **手动验证**：改 Public 后，在 Actions 页面手动点 Run workflow 重跑；若仍秒退，看运行页面的日志确认具体报错。

> 提示：彩票开奖监控（lottery-monitor.yml）同样依赖 Actions，若账号 Actions 受限，该定时任务也无法运行，需一并按上述步骤排查。
