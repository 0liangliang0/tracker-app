#!/usr/bin/env python3
"""
彩票开奖云端监控脚本（供 GitHub Actions 定时调用）。

流程：
  1. 读取 state/lottery-state.json 中每个彩种上次已推送的期号
  2. 从福彩/体彩官方接口抓取最新开奖
  3. 发现新期号 → 通过已配置的渠道推送开奖号码（不重复推送历史）
  4. 更新状态文件（由 workflow 提交回仓库，实现跨次运行的状态持久化）

推送渠道通过环境变量 / GitHub Secrets 配置，配置哪个就用哪个，可同时用多个：
  - SERVERCHAN_SCKEY        Server酱 · 微信推送（国内最常用）https://sct.ftqq.com
  - TELEGRAM_BOT_TOKEN
  + TELEGRAM_CHAT_ID        Telegram 机器人
  - SMTP_HOST / SMTP_PORT / SMTP_USER / SMTP_PASS / MAIL_TO   邮件
  - WECHAT_WORK_WEBHOOK     企业微信群机器人 Webhook

安全：所有密钥仅从环境变量读取，日志中不打印任何密钥值。
"""
import json
import os
import smtplib
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timezone, timedelta
from email.message import EmailMessage
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATE_FILE = ROOT / "state" / "lottery-state.json"

CWL_URL = "https://www.cwl.gov.cn/cwl_admin/front/cwlkj/search/kjxx/findDrawNotice?name={param}&issueCount={count}"
SPORT_URL = "https://webapi.sporttery.cn/gateway/lottery/getHistoryPageListV1.qry?gameNo={param}&provinceId=0&pageSize={count}&isVerify=1&pageNo=1"

# 彩种 -> (名称, 渠道, 接口参数)
LOTTERIES = {
    "ssq": ("双色球", "cwl", "ssq"),
    "dlt": ("超级大乐透", "sporttery", "85"),
    "3d":  ("福彩3D", "cwl", "3d"),
    "qlc": ("七乐彩", "cwl", "qlc"),
    "kl8": ("快乐8", "cwl", "kl8"),
    "pl3": ("排列3", "sporttery", "35"),
}

HEADERS = {
    "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
    "Accept": "application/json, text/plain, */*",
}


def log(msg):
    print(f"[{datetime.now(tz=timezone(timedelta(hours=8))).strftime('%m-%d %H:%M:%S')}] {msg}")


def fetch_latest(key, count=3):
    """抓取某彩种最近 count 期开奖，返回统一结构列表。"""
    name, provider, param = LOTTERIES[key]
    if provider == "cwl":
        url = CWL_URL.format(param=param, count=count)
        headers = dict(HEADERS, Referer="https://www.cwl.gov.cn/")
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        rows = []
        for it in data.get("result", []):
            rows.append({
                "issue": it.get("code", ""),
                "numbers": [x.strip() for x in it.get("red", "").split(",") if x.strip()],
                "special": [x.strip() for x in it.get("blue", "").split(",") if x.strip()] if it.get("blue") else [],
                "date": it.get("date", ""),
                "pool": it.get("poolmoney", ""),
            })
        return name, rows
    else:
        url = SPORT_URL.format(param=param, count=count)
        headers = dict(HEADERS, Referer="https://www.sporttery.cn/")
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        lst = data.get("value", {}).get("list", [])
        rows = []
        for it in lst:
            balls = [x.strip() for x in str(it.get("lotteryDrawResult", "")).split() if x.strip()]
            # 大乐透前区5+后区2；排列3三个号。用彩种区分前/后区数量。
            split = 5 if key == "dlt" else len(balls)
            rows.append({
                "issue": it.get("lotteryDrawNum", ""),
                "numbers": balls[:split],
                "special": balls[split:],
                "date": it.get("lotteryDrawTime", ""),
                "pool": str(it.get("poolBalanceAfterdraw", "") or ""),
            })
        return name, rows


def load_state():
    if STATE_FILE.exists():
        try:
            return json.loads(STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"watches": {}, "lastRun": None}


def save_state(state):
    state["lastRun"] = datetime.now(tz=timezone(timedelta(hours=8))).isoformat()
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8")


def fmt_numbers(draw):
    parts = [" ".join(draw["numbers"])]
    if draw["special"]:
        parts.append("+ " + " ".join(draw["special"]))
    return " ".join(parts)


# ---------- 推送渠道 ----------
def push_serverchan(title, body):
    key = os.environ.get("SERVERCHAN_SCKEY", "").strip()
    if not key:
        return None
    url = f"https://sctapi.ftqq.com/{key}.send"
    data = urllib.parse.urlencode({"title": title, "desp": body}).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/x-www-form-urlencoded"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        resp.read()
    return "Server酱(微信)"


def push_telegram(title, body):
    token = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
    chat = os.environ.get("TELEGRAM_CHAT_ID", "").strip()
    if not (token and chat):
        return None
    url = f"https://api.telegram.org/bot{token}/sendMessage"
    data = urllib.parse.urlencode({
        "chat_id": chat,
        "text": f"{title}\n\n{body}",
        "parse_mode": "HTML",
    }).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/x-www-form-urlencoded"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        resp.read()
    return "Telegram"


def push_mail(title, body):
    host = os.environ.get("SMTP_HOST", "").strip()
    user = os.environ.get("SMTP_USER", "").strip()
    pwd = os.environ.get("SMTP_PASS", "").strip()
    to = os.environ.get("MAIL_TO", "").strip()
    if not (host and user and pwd and to):
        return None
    port = int(os.environ.get("SMTP_PORT", "465") or 465)
    msg = EmailMessage()
    msg["Subject"] = title
    msg["From"] = user
    msg["To"] = to
    msg.set_content(body)
    if port == 465:
        with smtplib.SMTP_SSL(host, port, timeout=20) as s:
            s.login(user, pwd)
            s.send_message(msg)
    else:
        with smtplib.SMTP(host, port, timeout=20) as s:
            s.starttls()
            s.login(user, pwd)
            s.send_message(msg)
    return "邮件"


def push_wechat_work(title, body):
    webhook = os.environ.get("WECHAT_WORK_WEBHOOK", "").strip()
    if not webhook:
        return None
    payload = {"msgtype": "text", "text": {"content": f"{title}\n\n{body}"}}
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(webhook, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        resp.read()
    return "企业微信"


CHANNELS = [push_serverchan, push_telegram, push_mail, push_wechat_work]


def push_all(title, body):
    ok = []
    for fn in CHANNELS:
        try:
            r = fn(title, body)
            if r:
                ok.append(r)
        except Exception as exc:
            log(f"  推送渠道 {fn.__name__} 失败: {str(exc)[:120]}")
    return ok


def main():
    state = load_state()
    watches = state.get("watches", {})
    # 无任何关注彩种时，使用全部彩种，方便开箱即用
    active = list(LOTTERIES.keys())
    # 若用户配置了 ONLY_WATCH，则仅监控指定彩种（逗号分隔）
    only = os.environ.get("ONLY_WATCH", "").strip()
    if only:
        want = {x.strip() for x in only.split(",") if x.strip() in LOTTERIES}
        if want:
            active = list(want)

    new_draws = []
    errors = []
    for key in active:
        try:
            name, rows = fetch_latest(key, count=3)
            if not rows:
                continue
            latest = rows[0]
            prev = watches.get(key, {}).get("issue")
            # 首次运行（无历史）只记录，不推送历史开奖
            if prev is None:
                watches[key] = {"issue": latest["issue"], "name": name, "seenAt": latest["date"]}
                log(f"{name}: 初始化，记录最新期 {latest['issue']}（不推送历史）")
                continue
            if latest["issue"] != prev:
                new_draws.append((name, key, latest))
                watches[key] = {"issue": latest["issue"], "name": name, "seenAt": latest["date"]}
                log(f"{name}: 发现新一期 {prev} → {latest['issue']}")
            else:
                log(f"{name}: 无更新（{prev}）")
        except Exception as exc:
            errors.append((key, str(exc)))
            log(f"{key}: 抓取失败 {str(exc)[:120]}")

    if new_draws:
        lines = []
        for name, key, d in new_draws:
            pool = f"\n奖池：{int(d['pool']):,} 元" if d["pool"].isdigit() else ""
            lines.append(
                f"【{name} 第{d['issue']}期】\n"
                f"开奖号码：{fmt_numbers(d)}\n"
                f"开奖日期：{d['date']}{pool}"
            )
        body = "\n\n---\n\n".join(lines)
        delivered = push_all("🎱 彩票开奖结果", body)
        log(f"推送完成，成功渠道: {', '.join(delivered) if delivered else '无（未配置任何推送渠道）'}")
    else:
        log("本期无新开奖，跳过推送")

    state["watches"] = watches
    save_state(state)

    if errors:
        log(f"共有 {len(errors)} 个彩种抓取失败（不影响已成功的彩种）")
    log(f"运行结束，共发现 {len(new_draws)} 个新开奖")


if __name__ == "__main__":
    main()
