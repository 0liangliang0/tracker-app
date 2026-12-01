/* 事项追踪器 —— 网页版 PWA 核心逻辑 */
'use strict';

const LS = {
  items: 'tracker.items.v1',
  cats: 'tracker.categories.v1',
  settings: 'tracker.settings.v1',
  lotteryWatches: 'tracker.lottery.watches.v1',
  lotterySettings: 'tracker.lottery.settings.v1'
};

const COLORS = [
  ['#007AFF', '蓝'], ['#34C759', '绿'], ['#FF3B30', '红'], ['#FF9500', '橙'],
  ['#5856D6', '紫'], ['#FF2D55', '粉'], ['#00C7BE', '青'], ['#8E8E93', '灰']
];

const SYMBOLS = [
  'checkcircle', 'briefcase', 'heart', 'book', 'house', 'dollar', 'figure', 'pill',
  'phone', 'cal', 'bell', 'star', 'flag', 'bolt', 'leaf', 'cup', 'grid', 'tag',
  'flame', 'chart', 'note', 'clock'
];

const UNITS = [['minute', '分钟'], ['hour', '小时'], ['day', '天'], ['week', '周'], ['month', '月']];
const PRIORITIES = [
  ['low', '低', '#8E8E93', 'down'],
  ['medium', '中', '#007AFF', 'eq'],
  ['high', '高', '#FF9500', 'up'],
  ['urgent', '紧急', '#FF3B30', 'alert']
];
const WEEKDAYS = ['日', '一', '二', '三', '四', '五', '六'];

const defaultCats = [
  { id: 'c1', name: '工作', symbol: 'briefcase', color: '#007AFF' },
  { id: 'c2', name: '健康', symbol: 'heart', color: '#FF2D55' },
  { id: 'c3', name: '学习', symbol: 'book', color: '#5856D6' },
  { id: 'c4', name: '生活', symbol: 'house', color: '#34C759' },
  { id: 'c5', name: '财务', symbol: 'dollar', color: '#FF9500' }
];

const defaultSettings = {
  notificationsEnabled: true,
  defaultReminderTime: '09:00',
  autoCheckOnLaunch: true,
  showOverdueFirst: true,
  dark: false,
  lotteryEnabled: true,
  lotteryAutoCheck: true,
  lotteryProxy: ''
};

// 彩票彩种配置（开奖时间为预估，以官方公布为准）
const LOTTERY_TYPES = [
  { key: 'ssq', name: '双色球', symbol: 'tickets', color: '#FF3B30', weekdays: [0, 2, 4], hour: 21, minute: 15, main: 6, special: 1, schedule: '周二、四、日 21:15' },
  { key: 'dlt', name: '超级大乐透', symbol: 'chart', color: '#007AFF', weekdays: [1, 3, 6], hour: 21, minute: 0, main: 5, special: 2, schedule: '周一、三、六 21:00' },
  { key: '3d', name: '福彩3D', symbol: 'grid', color: '#FF9500', weekdays: [0, 1, 2, 3, 4, 5, 6], hour: 21, minute: 15, main: 3, special: 0, schedule: '每天 21:15' },
  { key: 'qlc', name: '七乐彩', symbol: 'star', color: '#5856D6', weekdays: [0, 1, 3, 5], hour: 21, minute: 15, main: 7, special: 1, schedule: '周一、三、五、日 21:15' },
  { key: 'kl8', name: '快乐8', symbol: 'flame', color: '#34C759', weekdays: [0, 1, 2, 3, 4, 5, 6], hour: 21, minute: 30, main: 20, special: 0, schedule: '每天 21:30' },
  { key: 'pl3', name: '排列3', symbol: 'tag', color: '#FF2D55', weekdays: [0, 1, 2, 3, 4, 5, 6], hour: 21, minute: 0, main: 3, special: 0, schedule: '每天 21:00' }
];

const state = {
  items: [],
  cats: [],
  settings: {},
  tab: 'items',
  search: '',
  filterCat: null,
  sort: 'due',
  onlyOverdue: false,
  draft: null,
  detailId: null,
  editingCatId: null,
  lotteryWatches: [],
  lotterySettings: {},
  lotteryError: ''
};

let timers = [];
let lotteryTimers = {};
let toastTimer = null;

// ---------- 工具 ----------
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
const uid = () => 'id-' + Date.now().toString(36) + '-' + Math.random().toString(36).slice(2, 8);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const icon = (name, cls = 'icon') => `<svg class="${cls}" viewBox="0 0 24 24"><use href="#i-${name}"/></svg>`;
const hexToRgba = (hex, a) => {
  const h = hex.replace('#', '');
  const r = parseInt(h.slice(0, 2), 16), g = parseInt(h.slice(2, 4), 16), b = parseInt(h.slice(4, 6), 16);
  return `rgba(${r},${g},${b},${a})`;
};
const fmtDate = d => {
  const date = new Date(d);
  return `${date.getMonth() + 1}月${date.getDate()}日 ${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
};

function freqText(f) {
  if (f.unit === 'week' && f.weekdays && f.weekdays.length) {
    return '每周 ' + f.weekdays.slice().sort().map(d => WEEKDAYS[d]).join('、');
  }
  const unit = UNITS.find(u => u[0] === f.unit)?.[1] || '天';
  return `每 ${f.value} ${unit}`;
}

function nextDate(freq, from = new Date()) {
  const d = new Date(from);
  switch (freq.unit) {
    case 'minute': d.setMinutes(d.getMinutes() + freq.value); break;
    case 'hour': d.setHours(d.getHours() + freq.value); break;
    case 'day': d.setDate(d.getDate() + freq.value); break;
    case 'month': d.setMonth(d.getMonth() + freq.value); break;
    case 'week':
      if (freq.weekdays && freq.weekdays.length) {
        let offset = 1;
        while (offset <= 7) {
          const w = (d.getDay() + offset) % 7;
          if (freq.weekdays.includes(w)) { d.setDate(d.getDate() + offset); return d; }
          offset++;
        }
        d.setDate(d.getDate() + 7);
      } else {
        d.setDate(d.getDate() + 7 * freq.value);
      }
      break;
  }
  return d;
}

function isOverdue(item) { return !item.paused && new Date(item.nextUpdateAt) <= new Date(); }

function daysUntil(item) {
  const a = new Date(); a.setHours(0, 0, 0, 0);
  const b = new Date(item.nextUpdateAt); b.setHours(0, 0, 0, 0);
  return Math.round((b - a) / 86400000);
}

function dueText(item) {
  if (item.paused) return '已暂停';
  const d = daysUntil(item);
  if (d < 0) return `逾期 ${Math.abs(d)} 天`;
  if (d === 0) return '今天到期';
  if (d === 1) return '明天到期';
  return `${d} 天后到期`;
}

function notificationDate(item) {
  const base = new Date(item.nextUpdateAt);
  const parts = (item.reminderTime || '09:00').split(':').map(Number);
  const d = new Date(base);
  d.setHours(parts[0] || 9, parts[1] || 0, 0, 0);
  if (d <= new Date()) return new Date(Date.now() + 60000);
  return d;
}

// ---------- 存储 ----------
function save() {
  try {
    localStorage.setItem(LS.items, JSON.stringify(state.items));
    localStorage.setItem(LS.cats, JSON.stringify(state.cats));
    localStorage.setItem(LS.settings, JSON.stringify(state.settings));
    localStorage.setItem(LS.lotteryWatches, JSON.stringify(state.lotteryWatches));
    localStorage.setItem(LS.lotterySettings, JSON.stringify(state.lotterySettings));
  } catch (e) { console.warn('保存失败', e); }
}

function load() {
  try {
    const i = localStorage.getItem(LS.items);
    const c = localStorage.getItem(LS.cats);
    const s = localStorage.getItem(LS.settings);
    const lw = localStorage.getItem(LS.lotteryWatches);
    const ls = localStorage.getItem(LS.lotterySettings);
    state.items = i ? JSON.parse(i) : seedItems();
    state.cats = c ? JSON.parse(c) : defaultCats.slice();
    state.settings = Object.assign({}, defaultSettings, s ? JSON.parse(s) : {});
    state.lotteryWatches = lw ? JSON.parse(lw) : [];
    state.lotterySettings = Object.assign({}, {
      lotteryEnabled: true, lotteryAutoCheck: true, lotteryProxy: ''
    }, ls ? JSON.parse(ls) : {});
  } catch (e) {
    state.items = seedItems(); state.cats = defaultCats.slice(); state.settings = { ...defaultSettings };
    state.lotteryWatches = []; state.lotterySettings = { lotteryEnabled: true, lotteryAutoCheck: true, lotteryProxy: '' };
  }
  if (!state.items.length && !localStorage.getItem(LS.items)) save();
}

function seedItems() {
  const now = new Date();
  const at = (days, hour = 9) => { const d = new Date(now); d.setDate(d.getDate() + days); d.setHours(hour, 0, 0, 0); return d.toISOString(); };
  return [
    {
      id: uid(), title: '每日冥想 10 分钟', note: '睡前记录心情与专注时长', categoryId: 'c2',
      priority: 'medium', tags: ['习惯', '健康'], symbol: 'heart', color: '#FF2D55',
      frequency: { value: 1, unit: 'day', weekdays: [] }, updateMode: 'manual',
      reminderEnabled: true, reminderTime: '21:00', nextUpdateAt: at(0, 21),
      createdAt: at(-7), paused: false, history: [{ id: uid(), at: at(-1), kind: 'manual' }]
    },
    {
      id: uid(), title: '整理每周工作周报', note: '汇总本周进展与下周计划', categoryId: 'c1',
      priority: 'high', tags: ['工作'], symbol: 'briefcase', color: '#007AFF',
      frequency: { value: 1, unit: 'week', weekdays: [5] }, updateMode: 'manual',
      reminderEnabled: true, reminderTime: '17:00', nextUpdateAt: at(2, 17),
      createdAt: at(-14), paused: false, history: [{ id: uid(), at: at(-5), kind: 'manual' }]
    },
    {
      id: uid(), title: '检查饮水与步数', note: '自动记录，无需手动确认', categoryId: 'c4',
      priority: 'low', tags: ['自动'], symbol: 'figure', color: '#34C759',
      frequency: { value: 2, unit: 'day', weekdays: [] }, updateMode: 'auto',
      reminderEnabled: true, reminderTime: '10:00', nextUpdateAt: at(1, 10),
      createdAt: at(-10), paused: false, history: []
    },
    {
      id: uid(), title: '核对月度账单', note: '信用卡、房租与订阅费用', categoryId: 'c5',
      priority: 'urgent', tags: ['财务'], symbol: 'dollar', color: '#FF9500',
      frequency: { value: 1, unit: 'month', weekdays: [] }, updateMode: 'manual',
      reminderEnabled: true, reminderTime: '09:00', nextUpdateAt: at(6, 9),
      createdAt: at(-30), paused: false, history: []
    }
  ];
}

// ---------- 业务操作 ----------
function getItem(id) { return state.items.find(x => x.id === id); }

function addItem(item) {
  if (!item.title.trim()) return;
  if (new Date(item.nextUpdateAt) <= new Date()) item.nextUpdateAt = nextDate(item.frequency).toISOString();
  state.items.push(item);
  save(); scheduleTimers(); render(); showToast('已添加事项');
}

function updateItem(item) {
  const i = state.items.findIndex(x => x.id === item.id);
  if (i >= 0) state.items[i] = item;
  save(); scheduleTimers(); render(); showToast('已保存修改');
}

function deleteItem(id) {
  state.items = state.items.filter(x => x.id !== id);
  localStorage.removeItem('notified.' + id);
  save(); scheduleTimers(); closeModal(); render(); showToast('已删除事项');
}

function togglePause(id) {
  const item = getItem(id); if (!item) return;
  item.paused = !item.paused;
  save(); scheduleTimers(); render();
  showToast(item.paused ? '已暂停追踪' : '已恢复追踪');
}

function confirmUpdate(id, skipped = false) {
  const item = getItem(id); if (!item) return;
  const base = new Date(Math.max(new Date(item.nextUpdateAt).getTime(), Date.now()));
  item.nextUpdateAt = nextDate(item.frequency, base).toISOString();
  item.history.unshift({ id: uid(), at: new Date().toISOString(), kind: skipped ? 'skipped' : 'manual' });
  if (item.paused) item.paused = false;
  localStorage.removeItem('notified.' + id);
  save(); scheduleTimers(); render();
  showToast(skipped ? '已跳过本周期' : '已确认更新');
}

function processAuto() {
  let changed = 0;
  state.items.forEach(item => {
    if (item.paused || item.updateMode !== 'auto' || new Date(item.nextUpdateAt) > new Date()) return;
    let next = new Date(item.nextUpdateAt);
    let guard = 0;
    while (next <= new Date() && guard < 100) { next = nextDate(item.frequency, next); guard++; }
    item.nextUpdateAt = next.toISOString();
    item.history.unshift({ id: uid(), at: new Date().toISOString(), kind: 'auto' });
    changed++;
  });
  if (changed) { save(); render(); showToast(`已自动滚动 ${changed} 个事项`); }
  return changed;
}

// ---------- 彩票追踪 ----------
function lotteryType(key) { return LOTTERY_TYPES.find(t => t.key === key) || LOTTERY_TYPES[0]; }

function lotteryNextDraw(type) {
  const now = new Date();
  const today = new Date(now);
  today.setHours(type.hour, type.minute, 0, 0);
  const wd = now.getDay();
  if (type.weekdays.includes(wd) && now < today) return today;
  let offset = 1;
  while (offset <= 7) {
    const cand = (wd + offset) % 7;
    if (type.weekdays.includes(cand)) {
      const d = new Date(today);
      d.setDate(d.getDate() + offset);
      return d;
    }
    offset++;
  }
  const d = new Date(today);
  d.setDate(d.getDate() + 1);
  return d;
}

function lotteryCountdown(type) {
  const ms = lotteryNextDraw(type).getTime() - Date.now();
  if (ms <= 0) return '即将开奖';
  const days = Math.floor(ms / 86400000);
  const hours = Math.floor((ms % 86400000) / 3600000);
  const mins = Math.floor((ms % 3600000) / 60000);
  if (days > 0) return `${days}天 ${hours}小时 后`;
  if (hours > 0) return `${hours}小时 ${mins}分 后`;
  return `${mins}分钟 后`;
}

function parseLotteryData(data, type) {
  if (data.state === 0 && Array.isArray(data.result)) {
    return data.result.map(item => ({
      issue: String(item.code || ''),
      type: type.key,
      numbers: String(item.red || '').split(',').map(s => s.trim()).filter(Boolean),
      special: String(item.blue || '').split(',').map(s => s.trim()).filter(Boolean),
      date: item.date || '',
      pool: item.poolmoney || ''
    }));
  }
  if (data.success && data.value && Array.isArray(data.value.list)) {
    return data.value.list.map(item => {
      const balls = String(item.lotteryDrawResult || '').split(/[\s,]+/).filter(Boolean);
      return {
        issue: String(item.lotteryDrawNum || ''),
        type: type.key,
        numbers: balls.slice(0, type.main),
        special: balls.slice(type.main, type.main + type.special),
        date: item.lotteryDrawTime || '',
        pool: item.poolBalanceAfterdraw || ''
      };
    });
  }
  throw new Error('开奖数据格式不正确');
}

async function fetchLottery(typeKey) {
  const type = lotteryType(typeKey);
  const proxy = (state.lotterySettings.lotteryProxy || '').replace(/\/$/, '');
  const path = `/api/lottery?type=${encodeURIComponent(typeKey)}&count=6`;
  const url = proxy ? proxy + path : path;
  let resp;
  try { resp = await fetch(url, { cache: 'no-store' }); }
  catch (e) { throw new Error('无法连接数据代理，请在设置中配置代理地址'); }
  if (!resp.ok) throw new Error('请求失败（HTTP ' + resp.status + '）');
  const data = await resp.json();
  if (data.error) throw new Error(data.error);
  return parseLotteryData(data, type);
}

function lotteryDrawText(draw) {
  const type = lotteryType(draw.type);
  if (type.key === 'ssq') return '红 ' + draw.numbers.join(' ') + ' · 蓝 ' + draw.special.join(' ');
  if (type.key === 'dlt') return '前区 ' + draw.numbers.join(' ') + ' · 后区 ' + draw.special.join(' ');
  return draw.numbers.join(' ');
}

function addLotteryWatch(key) {
  if (state.lotteryWatches.some(w => w.type === key)) return;
  state.lotteryWatches.push({
    id: uid(), type: key, enabled: true, notifyOnDraw: true,
    remindBeforeDraw: false, remindMinutes: 30,
    lastIssue: null, draws: [], lastChecked: null
  });
  save(); render();
  showToast('已添加关注，正在获取开奖信息');
  checkLottery();
}

function removeLotteryWatch(id) {
  clearTimeout(lotteryTimers[id]);
  delete lotteryTimers[id];
  state.lotteryWatches = state.lotteryWatches.filter(w => w.id !== id);
  save(); render(); showToast('已移除关注');
}

function scheduleLotteryRemind(watch) {
  clearTimeout(lotteryTimers[watch.id]);
  if (!watch.remindBeforeDraw || !watch.enabled) return;
  const type = lotteryType(watch.type);
  const fire = lotteryNextDraw(type).getTime() - watch.remindMinutes * 60000;
  const ms = fire - Date.now();
  if (ms > 1000 && ms < 30 * 86400000) {
    lotteryTimers[watch.id] = setTimeout(() => {
      notify('彩票开奖提醒', `${type.name} 预计 ${type.hour}:${String(type.minute).padStart(2, '0')} 开奖，记得查看`);
    }, ms);
  }
}

async function checkLottery() {
  if (!state.lotterySettings.lotteryEnabled) return;
  let ok = 0;
  state.lotteryError = '';
  for (const watch of state.lotteryWatches) {
    if (!watch.enabled) continue;
    try {
      const draws = await fetchLottery(watch.type);
      const latest = draws[0];
      if (!latest) continue;
      const isNew = latest.issue !== watch.lastIssue;
      const first = !watch.lastIssue;
      watch.draws = draws.slice(0, 10);
      watch.lastIssue = latest.issue;
      watch.lastChecked = new Date().toISOString();
      ok++;
      if (isNew && !first && watch.notifyOnDraw) {
        notify('彩票开奖 · ' + lotteryType(watch.type).name, `第${latest.issue}期　${lotteryDrawText(latest)}`);
      }
      scheduleLotteryRemind(watch);
    } catch (e) {
      state.lotteryError = lotteryType(watch.type).name + '：' + e.message;
    }
  }
  if (ok) state.lotterySettings.lastCheck = new Date().toISOString();
  save();
  if (state.tab === 'lottery') render();
}

function formatBall(num, color) { return `<span class="ball" style="background:${color}">${esc(num)}</span>`; }

// ---------- 通知 ----------
function clearTimers() { timers.forEach(clearTimeout); timers = []; }

function scheduleTimers() {
  clearTimers();
  if (!state.settings.notificationsEnabled || !('Notification' in window) || Notification.permission !== 'granted') return;
  state.items.forEach(item => {
    if (!item.reminderEnabled || item.paused) return;
    const ms = notificationDate(item).getTime() - Date.now();
    if (ms > 1000 && ms < 30 * 86400000) {
      timers.push(setTimeout(() => fireReminder(item.id), ms));
    }
  });
}

function fireReminder(id) {
  const item = getItem(id);
  if (!item || item.paused || new Date(item.nextUpdateAt) > new Date()) return;
  if (item.updateMode === 'auto') {
    processAuto();
    notify('事项已自动滚动', `「${item.title}」本周期完成，下次：${freqText(item.frequency)}`);
  } else {
    notify('事项追踪提醒', `「${item.title}」到期了，打开确认更新吧`);
  }
  scheduleTimers();
}

function checkDue() {
  const changed = processAuto();
  state.items.forEach(item => {
    if (item.paused || item.updateMode !== 'auto' || new Date(item.nextUpdateAt) > new Date()) return;
    const key = 'notified.' + item.id;
    const last = Number(localStorage.getItem(key) || 0);
    if (Date.now() - last > 3600000) {
      localStorage.setItem(key, String(Date.now()));
      notify('事项追踪提醒', `「${item.title}」到期了，打开确认更新吧`);
    }
  });
  scheduleTimers();
  if (changed) render();
}

function notify(title, body) {
  if (!state.settings.notificationsEnabled) return;
  if ('Notification' in window && Notification.permission === 'granted') {
    try { new Notification(title, { body, tag: 'tracker-' + Date.now(), icon: 'icon-192.png' }); } catch (e) { /* 某些环境不支持 */ }
  }
  showToast(body);
}

async function requestNotify() {
  if (!('Notification' in window)) { showToast('当前浏览器不支持通知'); return; }
  const p = await Notification.requestPermission();
  showToast(p === 'granted' ? '通知已开启' : '未获得通知权限');
  scheduleTimers();
}

function showToast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 2600);
}

// ---------- 渲染：主界面 ----------
function updateTopbar() {
  const titles = {
    items: ['事项追踪', '按时提醒，自动滚动'],
    stats: ['统计', '一览你的追踪进度'],
    lottery: ['彩票开奖', '自动获取开奖号码并推送'],
    settings: ['设置', '通知、分类与数据']
  };
  $('#pageTitle').textContent = titles[state.tab][0];
  $('#pageSubtitle').textContent = titles[state.tab][1];
  $('#app .icon-btn[data-action="add"]').style.display = (state.tab === 'items' || state.tab === 'lottery') ? '' : 'none';
  $$('.tab').forEach(b => b.classList.toggle('active', b.dataset.tab === state.tab));
  document.body.classList.toggle('dark', !!state.settings.dark);
  $('meta[name="theme-color"]')?.setAttribute('content', state.settings.dark ? '#000000' : '#f2f2f7');
}

function filteredItems() {
  let list = state.items.slice();
  if (state.filterCat) list = list.filter(x => x.categoryId === state.filterCat);
  if (state.onlyOverdue) list = list.filter(isOverdue);
  const q = state.search.trim().toLowerCase();
  if (q) list = list.filter(x => (x.title + ' ' + x.note + ' ' + x.tags.join(' ')).toLowerCase().includes(q));
  const prioVal = p => ({ urgent: 4, high: 3, medium: 2, low: 1 })[p] || 0;
  switch (state.sort) {
    case 'priority': list.sort((a, b) => prioVal(b.priority) - prioVal(a.priority)); break;
    case 'title': list.sort((a, b) => a.title.localeCompare(b.title, 'zh')); break;
    case 'created': list.sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt)); break;
    default:
      list.sort((a, b) => {
        if (state.settings.showOverdueFirst && isOverdue(a) !== isOverdue(b)) return isOverdue(a) ? -1 : 1;
        return new Date(a.nextUpdateAt) - new Date(b.nextUpdateAt);
      });
  }
  return list;
}

function renderItems() {
  const list = filteredItems();
  const cat = state.cats.find(c => c.id === state.filterCat);
  let html = `
    <div class="searchbar">${icon('search')}
      <input type="search" id="searchInput" placeholder="搜索事项、备注或标签" value="${esc(state.search)}">
    </div>
    <div class="toolrow">
      <div class="seg">
        <button data-sort="due" class="${state.sort === 'due' ? 'on' : ''}">到期</button>
        <button data-sort="priority" class="${state.sort === 'priority' ? 'on' : ''}">优先级</button>
        <button data-sort="title" class="${state.sort === 'title' ? 'on' : ''}">标题</button>
      </div>
      <button class="filter-chip ${cat || state.onlyOverdue ? 'active' : ''}" data-action="filter">${icon('filter')}${cat ? esc(cat.name) : (state.onlyOverdue ? '仅逾期' : '筛选')}</button>
    </div>`;
  if (!list.length) {
    html += `<div class="empty"><div class="big">${icon(state.items.length ? 'search' : 'list')}</div>
      <h3>${state.items.length ? '没有匹配的事项' : '还没有追踪事项'}</h3>
      <p>${state.items.length ? '试试调整搜索或筛选条件' : '点击右上角 + 添加，设置频次后会自动提醒或滚动'}</p></div>`;
  } else {
    html += '<div class="item-list">';
    list.forEach(item => {
      const p = PRIORITIES.find(x => x[0] === item.priority) || PRIORITIES[1];
      const overdue = isOverdue(item);
      const d = daysUntil(item);
      const dueCls = item.paused ? '' : (overdue ? 'overdue' : (d === 0 ? 'today' : ''));
      const cat = state.cats.find(c => c.id === item.categoryId);
      html += `<div class="item-row ${item.paused ? 'paused' : ''}" data-item-id="${item.id}">
        <div class="item-icon" style="background:${hexToRgba(item.color, .14)};color:${item.color}">${icon(item.symbol)}</div>
        <div class="item-body">
          <div class="item-title">${esc(item.title)}${item.updateMode === 'auto' ? `<span class="chip" style="background:${hexToRgba('#34C759', .14)};color:#34C759">自动</span>` : ''}</div>
          <div class="item-meta">
            ${cat ? `<span class="chip" style="background:${hexToRgba(cat.color, .14)};color:${cat.color}">${esc(cat.name)}</span>` : ''}
            <span class="chip soft">${freqText(item.frequency)}</span>
          </div>
          <div class="due ${dueCls}">${icon('clock')}${dueText(item)} · ${fmtDate(item.nextUpdateAt)}</div>
        </div>
        <div class="prio" style="color:${p[2]}">${icon(p[3])}<span>${p[1]}</span></div>
        ${item.updateMode === 'manual' && !item.paused ? `<button class="quick-check" data-action="quick" data-id="${item.id}" aria-label="确认更新">${icon('check')}</button>` : ''}
      </div>`;
    });
    html += '</div>';
  }
  return html;
}

function renderStats() {
  const active = state.items.filter(x => !x.paused).length;
  const overdue = state.items.filter(isOverdue).length;
  const updates = state.items.reduce((s, x) => s + x.history.length, 0);
  const manual = state.items.filter(x => x.updateMode === 'manual' && !x.paused).length;
  const auto = state.items.filter(x => x.updateMode === 'auto' && !x.paused).length;
  let html = `<div class="stats-grid">
    <div class="stat-card"><div class="value" style="color:var(--blue)">${state.items.length}</div><div class="label">全部事项</div></div>
    <div class="stat-card"><div class="value" style="color:var(--green)">${active}</div><div class="label">追踪中</div></div>
    <div class="stat-card"><div class="value" style="color:var(--red)">${overdue}</div><div class="label">已逾期</div></div>
    <div class="stat-card"><div class="value" style="color:var(--orange)">${updates}</div><div class="label">累计更新</div></div>
  </div>
  <div class="card"><div style="font-weight:600;display:flex;align-items:center;gap:7px">${icon('auto')}更新方式</div>
    <div class="mode-row">
      <div class="mode-box" style="background:${hexToRgba('#FF9500', .1)}"><div class="value" style="color:#FF9500">${manual}</div><div class="label">提醒确认</div></div>
      <div class="mode-box" style="background:${hexToRgba('#34C759', .1)}"><div class="value" style="color:#34C759">${auto}</div><div class="label">自动滚动</div></div>
    </div>
  </div>
  <div class="card"><div style="font-weight:600;display:flex;align-items:center;gap:7px;margin-bottom:6px">${icon('grid')}分类分布</div>`;
  state.cats.forEach(c => {
    const n = state.items.filter(x => x.categoryId === c.id).length;
    const pct = state.items.length ? Math.round(n / state.items.length * 100) : 0;
    html += `<div class="dist-row"><div class="dist-head"><span style="color:${c.color};display:flex;align-items:center;gap:6px">${icon(c.symbol)}${esc(c.name)}</span><span class="count">${n}</span></div>
      <div class="progress"><i style="width:${pct}%;background:${c.color}"></i></div></div>`;
  });
  const unc = state.items.filter(x => !x.categoryId).length;
  if (unc) html += `<div class="dist-row"><div class="dist-head"><span>未分类</span><span class="count">${unc}</span></div><div class="progress"><i style="width:${state.items.length ? unc / state.items.length * 100 : 0}%;background:var(--secondary)"></i></div></div>`;
  html += '</div>';
  html += `<div class="card"><div style="font-weight:600;display:flex;align-items:center;gap:7px;margin-bottom:6px">${icon('flag')}优先级分布</div>`;
  PRIORITIES.forEach(p => {
    const n = state.items.filter(x => x.priority === p[0]).length;
    const pct = state.items.length ? Math.round(n / state.items.length * 100) : 0;
    html += `<div class="dist-row"><div class="dist-head"><span style="color:${p[2]}">${p[1]}</span><span class="count">${n}</span></div>
      <div class="progress"><i style="width:${pct}%;background:${p[2]}"></i></div></div>`;
  });
  html += '</div>';
  return html;
}

function renderSettings() {
  const s = state.settings;
  const row = (ic, label, right, action) => `<div class="set-row" ${action ? `data-action="${action}"` : ''}>${icon(ic)}<span class="label">${label}</span>${right || ''}</div>`;
  const toggle = (on, action) => `<button class="toggle ${on ? 'on' : ''}" data-action="${action}" aria-label="开关"></button>`;
  let html = `<div class="settings-group"><div class="group-title">通知</div><div class="settings-card">
    ${row('bell', '启用提醒', toggle(s.notificationsEnabled, 'toggle-notify'))}
    ${row('refresh', '请求通知权限', '<span class="value">点击开启</span>', 'ask-notify')}
    <div class="set-row">${icon('clock')}<span class="label">默认提醒时间</span><input type="time" class="input" style="width:110px;padding:7px 9px;text-align:center" value="${s.defaultReminderTime}" data-field="defaultTime"></div>
    ${row('auto', '启动时自动检查到期', toggle(s.autoCheckOnLaunch, 'toggle-autocheck'))}
  </div></div>`;
  html += `<div class="settings-group"><div class="group-title">显示</div><div class="settings-card">
    ${row('moon', '深色模式', toggle(s.dark, 'toggle-dark'))}
    ${row('alert', '逾期事项优先', toggle(s.showOverdueFirst, 'toggle-overdue-first'))}
  </div></div>`;
  html += `<div class="settings-group"><div class="group-title">彩票开奖</div><div class="settings-card">
    ${row('tickets', '启用彩票追踪', toggle(s.lotteryEnabled, 'toggle-lottery-enabled'))}
    ${row('auto', '启动时自动检查开奖', toggle(s.lotteryAutoCheck, 'toggle-lottery-autocheck'))}
    <div class="set-row">${icon('refresh')}<span class="label">数据代理地址</span><input class="input" style="width:170px;padding:7px;font-size:12px" data-field="lotteryProxy" placeholder="留空用同源 /api" value="${esc(s.lotteryProxy || '')}"></div>
    <div class="set-row"><span class="label" style="font-size:11.5px;color:var(--secondary);line-height:1.6">留空表示使用当前站点的同源代理（需运行 server.py）。也可填写你自己的代理服务根地址。</span></div>
  </div></div>`;
  html += `<div class="settings-group"><div class="group-title">分类管理</div><div class="settings-card">`;
  state.cats.forEach(c => {
    html += `<div class="set-row" data-action="edit-cat" data-id="${c.id}"><span style="color:${c.color}">${icon(c.symbol)}</span><span class="label">${esc(c.name)}</span>${icon('chev')}</div>`;
  });
  html += row('plus', '新增分类', '', 'add-cat') + '</div></div>';
  html += `<div class="settings-group"><div class="group-title">数据</div><div class="settings-card">
    ${row('export', '导出数据', '<span class="value">复制 JSON</span>', 'export')}
    ${row('import', '导入数据', '<span class="value">粘贴 JSON</span>', 'import')}
    ${row('trash', '清空全部数据', '<span class="value" style="color:var(--red)">危险</span>', 'clear-all')}
  </div></div>`;
  html += `<div class="settings-group"><div class="group-title">关于</div><div class="settings-card">
    <div class="set-row"><span class="label">版本</span><span class="value">1.0.0 · PWA</span></div>
    <div class="set-row"><span class="label" style="line-height:1.6;color:var(--secondary);font-size:12px">事项追踪器 · 支持提醒确认与自动滚动两种模式<br>添加到主屏幕后体验更佳</span></div>
  </div></div>`;
  return html;
}

function renderLottery() {
  let html = `<div class="card lottery-intro">
    <div style="font-weight:600;display:flex;align-items:center;gap:7px">${icon('tickets')}自动获取开奖号码</div>
    <p class="hint">添加关注的彩种后，App 会从官方渠道获取最新开奖结果。发现新一期时推送开奖号码，也可设置开奖前提醒。</p>
    ${state.lotteryError ? `<p class="hint" style="color:var(--red)">${esc(state.lotteryError)}</p>` : ''}
    ${state.lotterySettings.lastCheck ? `<p class="hint">上次检查：${fmtDate(state.lotterySettings.lastCheck)}</p>` : ''}
  </div>`;

  html += `<div class="section-title">正在关注 <button class="text-btn" data-action="add-lottery">${icon('plus')} 添加</button></div>`;

  if (!state.lotteryWatches.length) {
    html += `<div class="empty"><div class="big">${icon('tickets')}</div><h3>还没有关注的彩种</h3><p>点击右上角 + 添加，自动追踪开奖号码</p></div>`;
  } else {
    html += '<div class="item-list">';
    state.lotteryWatches.forEach(w => {
      const t = lotteryType(w.type);
      const latest = w.draws[0];
      html += `<div class="card lottery-card">
        <div class="lottery-head">
          <div class="item-icon" style="background:${hexToRgba(t.color, .14)};color:${t.color}">${icon(t.symbol)}</div>
          <div style="flex:1;min-width:0">
            <div style="font-weight:600;font-size:15px">${esc(t.name)}</div>
            <div class="hint">${t.schedule}</div>
          </div>
          <button class="toggle ${w.enabled ? 'on' : ''}" data-action="toggle-lottery" data-id="${w.id}" aria-label="启用"></button>
        </div>
        <div class="lottery-count"><span class="hint">下期预计开奖</span><strong style="color:${t.color}">${lotteryCountdown(t)}</strong></div>
        ${latest ? `<div class="lottery-balls">
          <span class="hint">第${esc(latest.issue)}期</span>
          ${latest.numbers.slice(0, 8).map(n => formatBall(n, t.color)).join('')}
          ${latest.numbers.length > 8 ? `<span class="hint">+${latest.numbers.length - 8}</span>` : ''}
          ${latest.special.map(n => formatBall(n, '#FF9500')).join('')}
        </div>` : '<p class="hint">正在获取开奖信息…</p>'}
        <div class="lottery-opts">
          <div class="set-row" style="padding:8px 0;border:0">${icon('bell')}<span class="label">开奖后推送号码</span>${toggleHtml(w.notifyOnDraw, 'toggle-lottery-draw', w.id)}</div>
          <div class="set-row" style="padding:8px 0;border:0">${icon('clock')}<span class="label">开奖前提醒</span>${toggleHtml(w.remindBeforeDraw, 'toggle-lottery-remind', w.id)}</div>
          ${w.remindBeforeDraw ? `<div class="stepper" style="margin-top:4px"><span class="step-label">提前提醒</span><span class="ctrl"><button data-action="lottery-remind-minus" data-id="${w.id}">−</button><span class="num">${w.remindMinutes}分</span><button data-action="lottery-remind-plus" data-id="${w.id}">+</button></span></div>` : ''}
        </div>
        <div class="btn-row" style="margin:10px 0 0">
          <button class="btn gray" data-action="lottery-history" data-id="${w.id}">${icon('clock')}开奖历史</button>
          <button class="btn red" data-action="remove-lottery" data-id="${w.id}">${icon('trash')}移除</button>
        </div>
      </div>`;
    });
    html += '</div>';
  }
  return html;
}

function openLotteryAdd() {
  const available = LOTTERY_TYPES.filter(t => !state.lotteryWatches.some(w => w.type === t.key));
  let html = `<div class="sheet-header"><button class="text-btn gray" data-action="close-sheet">取消</button><h2>添加关注彩种</h2><button class="text-btn bold" data-action="close-sheet">完成</button></div>
  <div class="sheet-body">`;
  available.forEach(t => {
    html += `<div class="option-row" data-action="pick-lottery" data-id="${t.key}">
      <span class="item-icon" style="width:32px;height:32px;background:${hexToRgba(t.color, .14)};color:${t.color}">${icon(t.symbol)}</span>
      <span style="flex:1"><b>${t.name}</b><br><small class="hint">${t.schedule}</small></span>
      ${icon('plus')}
    </div>`;
  });
  if (!available.length) html += '<p class="hint">已关注全部彩种</p>';
  html += '</div>';
  showSheet(html);
}

function openLotteryHistory(id) {
  const w = state.lotteryWatches.find(x => x.id === id);
  if (!w) return;
  const t = lotteryType(w.type);
  let html = `<div class="modal-header"><button class="text-btn gray" data-action="close-modal">关闭</button><h2>${t.name} · 开奖历史</h2><button class="text-btn bold" data-action="close-modal">完成</button></div>
  <div class="modal-body">`;
  if (!w.draws.length) {
    html += '<p class="hint">暂无开奖记录</p>';
  } else {
    w.draws.forEach(d => {
      html += `<div class="card">
        <div style="display:flex;align-items:center"><b>第${esc(d.issue)}期</b><span class="hint" style="margin-left:auto">${esc(d.date)}</span></div>
        <div class="lottery-balls" style="margin-top:8px">
          ${d.numbers.map(n => formatBall(n, t.color)).join('')}
          ${d.special.map(n => formatBall(n, '#FF9500')).join('')}
        </div>
        ${d.pool ? `<p class="hint">奖池：${esc(d.pool)}</p>` : ''}
      </div>`;
    });
  }
  html += '</div>';
  showModal(html);
}

function render() {
  updateTopbar();
  $('#main').innerHTML = state.tab === 'items' ? renderItems()
    : state.tab === 'stats' ? renderStats()
    : state.tab === 'lottery' ? renderLottery()
    : renderSettings();
  const search = $('#searchInput');
  if (search) {
    search.oninput = e => {
      state.search = e.target.value;
      const pos = e.target.selectionStart;
      render();
      const el = $('#searchInput'); if (el) { el.focus(); el.setSelectionRange(pos, pos); }
    };
  }
}

// ---------- 模态：编辑器 ----------
function openEditor(id) {
  const item = id ? getItem(id) : null;
  state.draft = item ? JSON.parse(JSON.stringify(item)) : {
    id: uid(), title: '', note: '', categoryId: state.cats[0]?.id || null,
    priority: 'medium', tags: [], symbol: 'checkcircle', color: '#007AFF',
    frequency: { value: 1, unit: 'day', weekdays: [] }, updateMode: 'manual',
    reminderEnabled: true, reminderTime: state.settings.defaultReminderTime,
    nextUpdateAt: new Date(Date.now() + 86400000).toISOString(),
    createdAt: new Date().toISOString(), paused: false, history: []
  };
  const d = state.draft;
  const opts = (arr, sel) => arr.map(([v, l]) => `<option value="${v}" ${v === sel ? 'selected' : ''}>${l}</option>`).join('');
  let html = `<div class="modal-header"><button class="text-btn gray" data-action="close-modal">取消</button><h2>${item ? '编辑事项' : '新增事项'}</h2><button class="text-btn bold" data-action="save-item">保存</button></div>
  <div class="modal-body">
    <div class="form-group"><label class="form-label">事项名称</label><input class="input" data-field="title" value="${esc(d.title)}" placeholder="例如：每周整理周报"></div>
    <div class="form-group"><label class="form-label">备注</label><textarea class="input" data-field="note" placeholder="补充说明（可选）">${esc(d.note)}</textarea></div>
    <div class="form-group"><label class="form-label">分类与优先级</label><div class="inline-fields">
      <div class="select-wrap"><select class="select" data-field="categoryId"><option value="">无分类</option>${state.cats.map(c => `<option value="${c.id}" ${c.id === d.categoryId ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></div>
      <div class="select-wrap"><select class="select" data-field="priority">${opts([['low', '低'], ['medium', '中'], ['high', '高'], ['urgent', '紧急']], d.priority)}</select></div>
    </div></div>
    <div class="form-group"><label class="form-label">图标</label><div class="symbol-grid">${SYMBOLS.map(sym => `<div class="symbol-cell ${sym === d.symbol ? 'on' : ''}" data-symbol="${sym}">${icon(sym)}</div>`).join('')}</div></div>
    <div class="form-group"><label class="form-label">颜色</label><div class="color-grid">${COLORS.map(([hex, name]) => `<div class="color-dot ${hex === d.color ? 'on' : ''}" data-color="${hex}" style="background:${hex}" title="${name}">${hex === d.color ? icon('check') : ''}</div>`).join('')}</div></div>
    <div class="form-group"><label class="form-label">标签</label><div class="tag-list" id="tagList">${d.tags.map((t, i) => `<span class="tag-pill" style="background:${hexToRgba(d.color, .14)};color:${d.color}">${esc(t)}<button data-remove-tag="${i}">${icon('x')}</button></span>`).join('')}</div>
      <div class="inline-fields"><input class="input" id="tagInput" placeholder="输入标签"><button class="btn blue" style="flex:0 0 70px" data-action="add-tag">添加</button></div>
    </div>
    <div class="form-group"><label class="form-label">更新频次</label>
      <div class="stepper"><span class="step-label">每 <b class="step-num">${d.frequency.value}</b> <span class="step-unit">${UNITS.find(u => u[0] === d.frequency.unit)[1]}</span></span>
        <span class="ctrl"><button data-action="freq-minus">−</button><button data-action="freq-plus">+</button></span></div>
      <div class="select-wrap" style="margin-top:9px"><select class="select" data-field="unit">${opts(UNITS, d.frequency.unit)}</select></div>
      <div id="weekdayWrap" style="${d.frequency.unit === 'week' ? '' : 'display:none'}"><p class="hint">固定星期（不选则按周数滚动）</p>
        <div class="weekday-grid">${WEEKDAYS.map((w, i) => `<button class="${d.frequency.weekdays.includes(i) ? 'on' : ''}" data-weekday="${i}">${w}</button>`).join('')}</div></div>
    </div>
    <div class="form-group"><label class="form-label">更新方式</label>
      <div class="select-wrap"><select class="select" data-field="updateMode">
        <option value="manual" ${d.updateMode === 'manual' ? 'selected' : ''}>提醒确认 · 到期通知我</option>
        <option value="auto" ${d.updateMode === 'auto' ? 'selected' : ''}>自动滚动 · 自动生成记录</option>
      </select></div><p class="hint" id="modeHint">${d.updateMode === 'auto' ? '到期后自动生成记录并顺延到下一周期' : '到期后通知你，由你确认更新'}</p>
    </div>
    <div class="form-group"><label class="form-label">提醒设置</label>
      <div class="set-row" style="background:var(--card-solid);border-radius:11px 11px 0 0;border:0.5px solid var(--separator)">${icon('bell')}<span class="label">启用提醒</span>${toggleHtml(d.reminderEnabled, 'toggle-draft-reminder')}</div>
      <div style="background:var(--card-solid);border:0.5px solid var(--separator);border-top:0;border-radius:0 0 11px 11px;padding:10px 13px;display:flex;align-items:center;gap:10px">
        ${icon('clock')}<span style="flex:1;font-size:14px">提醒时间</span><input type="time" class="input" style="width:110px;padding:7px;text-align:center" value="${d.reminderTime}" data-field="reminderTime">
      </div>
      <p class="hint">首次到期时间</p>
      <input type="datetime-local" class="input" data-field="nextUpdateAt" value="${toLocalInput(d.nextUpdateAt)}">
    </div>
  </div>`;
  showModal(html);
}

function toggleHtml(on, action, id) { return `<button class="toggle ${on ? 'on' : ''}" data-action="${action}" ${id ? `data-id="${id}"` : ''}></button>`; }

function toLocalInput(iso) {
  const d = new Date(iso);
  const p = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`;
}

function readDraft() {
  const root = $('#modalRoot');
  const val = f => $(`[data-field="${f}"]`, root)?.value;
  const d = state.draft;
  d.title = val('title') || '';
  d.note = val('note') || '';
  d.categoryId = val('categoryId') || null;
  d.priority = val('priority') || 'medium';
  d.symbol = $('.symbol-cell.on', root)?.dataset.symbol || 'checkcircle';
  d.color = $('.color-dot.on', root)?.dataset.color || '#007AFF';
  d.frequency.unit = val('unit') || 'day';
  d.frequency.weekdays = $$('[data-weekday].on', root).map(b => Number(b.dataset.weekday));
  d.updateMode = val('updateMode') || 'manual';
  d.reminderTime = val('reminderTime') || '09:00';
  const dt = val('nextUpdateAt');
  if (dt) d.nextUpdateAt = new Date(dt).toISOString();
  return d;
}

function showModal(html) {
  $('#modalRoot').innerHTML = `<div class="backdrop" data-action="close-modal"></div><div class="modal">${html}</div>`;
  $('#modalRoot').classList.add('open');
  $('#modalRoot').setAttribute('aria-hidden', 'false');
}

function closeModal() {
  $('#modalRoot').classList.remove('open');
  $('#modalRoot').setAttribute('aria-hidden', 'true');
  setTimeout(() => { if (!$('#modalRoot').classList.contains('open')) $('#modalRoot').innerHTML = ''; }, 320);
}

function showSheet(html) {
  $('#filterRoot').innerHTML = `<div class="backdrop" data-action="close-sheet"></div><div class="sheet">${html}</div>`;
  $('#filterRoot').classList.add('open');
  $('#filterRoot').setAttribute('aria-hidden', 'false');
}

function closeSheet() {
  $('#filterRoot').classList.remove('open');
  $('#filterRoot').setAttribute('aria-hidden', 'true');
  setTimeout(() => { if (!$('#filterRoot').classList.contains('open')) $('#filterRoot').innerHTML = ''; }, 320);
}

// ---------- 模态：详情 ----------
function openDetail(id) {
  const item = getItem(id); if (!item) return;
  state.detailId = id;
  const p = PRIORITIES.find(x => x[0] === item.priority) || PRIORITIES[1];
  const cat = state.cats.find(c => c.id === item.categoryId);
  let html = `<div class="modal-header"><button class="text-btn gray" data-action="close-modal">关闭</button><h2>事项详情</h2><button class="text-btn" data-action="edit-from-detail">${icon('edit')}</button></div>
  <div class="modal-body">
    <div class="detail-hero">
      <div class="item-icon" style="background:${hexToRgba(item.color, .14)};color:${item.color}">${icon(item.symbol)}</div>
      <h2>${esc(item.title)}</h2>
      <div class="due ${isOverdue(item) ? 'overdue' : ''}">${icon('clock')}${dueText(item)}</div>
    </div>
    <div class="card">
      <div class="detail-row"><span class="icon">${icon('folder')}</span><span class="k">分类</span><span class="v">${cat ? esc(cat.name) : '无分类'}</span></div>
      <div class="detail-row"><span class="icon">${icon(p[3])}</span><span class="k">优先级</span><span class="v" style="color:${p[2]}">${p[1]}</span></div>
      <div class="detail-row"><span class="icon">${icon('auto')}</span><span class="k">更新频次</span><span class="v">${freqText(item.frequency)}</span></div>
      <div class="detail-row"><span class="icon">${icon(item.updateMode === 'auto' ? 'auto' : 'bell')}</span><span class="k">更新方式</span><span class="v">${item.updateMode === 'auto' ? '自动滚动' : '提醒确认'}</span></div>
      <div class="detail-row"><span class="icon">${icon('bell')}</span><span class="k">提醒</span><span class="v">${item.reminderEnabled ? item.reminderTime : '关闭'}</span></div>
      <div class="detail-row"><span class="icon">${icon('cal')}</span><span class="k">下次更新</span><span class="v">${fmtDate(item.nextUpdateAt)}</span></div>
      <div class="detail-row"><span class="icon">${icon('flame')}</span><span class="k">连续更新</span><span class="v">${item.history.filter(h => h.kind !== 'skipped').length} 次</span></div>
      ${item.tags.length ? `<div class="detail-row"><span class="icon">${icon('tag')}</span><span class="k">标签</span><span class="v">${item.tags.map(t => `<span class="chip" style="background:${hexToRgba(item.color, .14)};color:${item.color}">${esc(t)}</span>`).join(' ')}</span></div>` : ''}
      ${item.note ? `<div class="detail-row"><span class="icon">${icon('note')}</span><span class="k">备注</span><span class="v" style="white-space:pre-wrap;text-align:right">${esc(item.note)}</span></div>` : ''}
    </div>
    <div class="btn-row">
      <button class="btn green" data-action="confirm" data-id="${item.id}">${icon('check')}确认更新</button>
      <button class="btn gray" data-action="skip" data-id="${item.id}">${icon('chev')}跳过</button>
    </div>
    <div class="btn-row">
      <button class="btn gray" data-action="pause" data-id="${item.id}">${icon(item.paused ? 'play' : 'pause')}${item.paused ? '恢复追踪' : '暂停追踪'}</button>
      <button class="btn red" data-action="delete" data-id="${item.id}">${icon('trash')}删除</button>
    </div>
    <div class="card"><div style="font-weight:600;display:flex;align-items:center;gap:7px;margin-bottom:5px">${icon('clock')}更新历史 <span style="margin-left:auto;color:var(--secondary);font-size:12px;font-weight:400">共 ${item.history.length} 条</span></div>
      ${item.history.length ? item.history.slice(0, 20).map(h => `<div class="history-row">
        ${icon(h.kind === 'auto' ? 'auto' : h.kind === 'skipped' ? 'chev' : 'check')}
        <span>${h.kind === 'auto' ? '自动滚动' : h.kind === 'skipped' ? '已跳过' : '手动确认'}</span>
        <span class="time">${fmtDate(h.at)}</span></div>`).join('') : '<p class="hint">暂无记录</p>'}
    </div>
  </div>`;
  showModal(html);
}

// ---------- 筛选面板 ----------
function openFilter() {
  let html = `<div class="sheet-header"><button class="text-btn gray" data-action="close-sheet">取消</button><h2>筛选与排序</h2><button class="text-btn bold" data-action="close-sheet">完成</button></div>
  <div class="sheet-body">
    <div class="filter-section"><h3>分类</h3>
      <div class="option-row ${!state.filterCat ? 'on' : ''}" data-action="pick-cat" data-id=""><span>全部分类</span>${!state.filterCat ? `<span class="check">${icon('check')}</span>` : ''}</div>
      ${state.cats.map(c => `<div class="option-row ${state.filterCat === c.id ? 'on' : ''}" data-action="pick-cat" data-id="${c.id}"><span style="color:${c.color}">${icon(c.symbol)}</span><span>${esc(c.name)}</span>${state.filterCat === c.id ? `<span class="check">${icon('check')}</span>` : ''}</div>`).join('')}
    </div>
    <div class="filter-section"><h3>排序</h3>
      ${[['due', '到期时间'], ['priority', '优先级'], ['title', '标题'], ['created', '创建时间']].map(([v, l]) => `<div class="option-row ${state.sort === v ? 'on' : ''}" data-action="pick-sort" data-id="${v}"><span>${l}</span>${state.sort === v ? `<span class="check">${icon('check')}</span>` : ''}</div>`).join('')}
    </div>
    <div class="filter-section"><h3>选项</h3>
      <div class="set-row" style="background:var(--card-solid);border-radius:11px">${icon('alert')}<span class="label">逾期优先显示</span>${toggleHtml(state.settings.showOverdueFirst, 'toggle-overdue-first')}</div>
      <div class="set-row" style="background:var(--card-solid);border-radius:11px;margin-top:8px">${icon('filter')}<span class="label">只看逾期</span>${toggleHtml(state.onlyOverdue, 'toggle-only-overdue')}</div>
    </div>
  </div>`;
  showSheet(html);
}

// ---------- 分类编辑 ----------
function openCatEditor(id) {
  const cat = id ? state.cats.find(c => c.id === id) : null;
  state.editingCatId = id || null;
  const c = cat || { id: uid(), name: '', symbol: 'folder', color: '#007AFF' };
  const exists = !!cat;
  let html = `<div class="sheet-header"><button class="text-btn gray" data-action="close-sheet">取消</button><h2>${exists ? '编辑分类' : '新增分类'}</h2><button class="text-btn bold" data-action="save-cat">保存</button></div>
  <div class="sheet-body">
    <div class="form-group"><label class="form-label">分类名称</label><input class="input" data-field="catName" value="${esc(c.name)}" placeholder="例如：工作"></div>
    <div class="form-group"><label class="form-label">图标</label><div class="symbol-grid">${SYMBOLS.map(s => `<div class="symbol-cell ${s === c.symbol ? 'on' : ''}" data-cat-symbol="${s}">${icon(s)}</div>`).join('')}</div></div>
    <div class="form-group"><label class="form-label">颜色</label><div class="color-grid">${COLORS.map(([hex, n]) => `<div class="color-dot ${hex === c.color ? 'on' : ''}" data-cat-color="${hex}" style="background:${hex}">${hex === c.color ? icon('check') : ''}</div>`).join('')}</div></div>
    ${exists ? `<button class="btn red" data-action="delete-cat" data-id="${c.id}">${icon('trash')}删除分类</button>` : ''}
  </div>`;
  showSheet(html);
}

// ---------- 导入导出 ----------
function openExport() {
  const text = JSON.stringify({ items: state.items, cats: state.cats, settings: state.settings }, null, 2);
  navigator.clipboard?.writeText(text).catch(() => {});
  showModal(`<div class="modal-header"><button class="text-btn gray" data-action="close-modal">关闭</button><h2>导出数据</h2><button class="text-btn bold" data-action="copy-export">复制</button></div>
    <div class="modal-body"><p class="hint" style="margin-bottom:10px">已尝试复制到剪贴板。也可长按下方文本全选复制。</p>
    <textarea class="input" id="exportText" style="min-height:320px;font-family:monospace;font-size:11px">${esc(text)}</textarea></div>`);
  showToast('已复制到剪贴板');
}

function openImport() {
  showModal(`<div class="modal-header"><button class="text-btn gray" data-action="close-modal">取消</button><h2>导入数据</h2><button class="text-btn bold" data-action="do-import">导入</button></div>
    <div class="modal-body"><p class="hint" style="margin-bottom:10px">粘贴之前导出的 JSON 文本。导入将覆盖当前所有数据。</p>
    <textarea class="input" id="importText" style="min-height:320px;font-family:monospace;font-size:11px" placeholder="粘贴 JSON..."></textarea></div>`);
}

// ---------- 事件处理 ----------
function handleAction(action, ds, el) {
  switch (action) {
    case 'add': if (state.tab === 'lottery') openLotteryAdd(); else openEditor(null); break;
    case 'filter': openFilter(); break;
    case 'close-modal': closeModal(); break;
    case 'close-sheet': closeSheet(); break;
    case 'quick': confirmUpdate(ds.id); break;
    case 'save-item': {
      const d = readDraft();
      if (!d.title.trim()) { showToast('请输入事项名称'); return; }
      const exists = state.items.some(x => x.id === d.id);
      if (exists) updateItem(d); else addItem(d);
      closeModal(); break;
    }
    case 'freq-minus': case 'freq-plus': {
      const d = state.draft;
      d.frequency.value = Math.max(1, Math.min(365, d.frequency.value + (action === 'freq-plus' ? 1 : -1)));
      $('.step-num', $('#modalRoot')).textContent = d.frequency.value;
      break;
    }
    case 'add-tag': {
      const input = $('#tagInput'); const tag = input?.value.trim();
      if (!tag || state.draft.tags.includes(tag)) return;
      state.draft.tags.push(tag);
      const list = $('#tagList');
      list.insertAdjacentHTML('beforeend', `<span class="tag-pill" style="background:${hexToRgba(state.draft.color, .14)};color:${state.draft.color}">${esc(tag)}<button data-remove-tag="${state.draft.tags.length - 1}">${icon('x')}</button></span>`);
      input.value = ''; break;
    }
    case 'toggle-draft-reminder': {
      state.draft.reminderEnabled = !state.draft.reminderEnabled;
      el.classList.toggle('on', state.draft.reminderEnabled); break;
    }
    case 'edit-from-detail': { const id = state.detailId; closeModal(); setTimeout(() => openEditor(id), 320); break; }
    case 'confirm': confirmUpdate(ds.id); closeModal(); break;
    case 'skip': confirmUpdate(ds.id, true); closeModal(); break;
    case 'pause': togglePause(ds.id); if (state.detailId) setTimeout(() => openDetail(state.detailId), 20); break;
    case 'delete': {
      if (confirm('确定删除该事项及其历史记录？')) deleteItem(ds.id);
      break;
    }
    case 'toggle-notify': state.settings.notificationsEnabled = !state.settings.notificationsEnabled; save(); scheduleTimers(); render(); break;
    case 'toggle-autocheck': state.settings.autoCheckOnLaunch = !state.settings.autoCheckOnLaunch; save(); render(); break;
    case 'toggle-dark': state.settings.dark = !state.settings.dark; save(); render(); break;
    case 'toggle-overdue-first': state.settings.showOverdueFirst = !state.settings.showOverdueFirst; save(); render(); break;
    case 'toggle-only-overdue': state.onlyOverdue = !state.onlyOverdue; render(); break;
    case 'pick-cat': state.filterCat = ds.id || null; closeSheet(); render(); break;
    case 'pick-sort': state.sort = ds.id; closeSheet(); render(); break;
    case 'ask-notify': requestNotify(); break;
    case 'add-cat': openCatEditor(null); break;
    case 'edit-cat': openCatEditor(ds.id); break;
    case 'save-cat': {
      const root = $('#filterRoot').classList.contains('open') ? $('#filterRoot') : $('#modalRoot');
      const name = $('[data-field="catName"]', root)?.value.trim();
      if (!name) { showToast('请输入分类名称'); return; }
      const sym = $('[data-cat-symbol].on', root)?.dataset.catSymbol || 'folder';
      const color = $('[data-cat-color].on', root)?.dataset.catColor || '#007AFF';
      if (state.editingCatId) {
        const c = state.cats.find(x => x.id === state.editingCatId);
        if (c) Object.assign(c, { name, symbol: sym, color });
      } else {
        state.cats.push({ id: uid(), name, symbol: sym, color });
      }
      save(); closeSheet(); render(); showToast('分类已保存'); break;
    }
    case 'delete-cat': {
      if (!confirm('删除分类？该分类下事项将变为未分类。')) return;
      state.cats = state.cats.filter(c => c.id !== ds.id);
      state.items.forEach(i => { if (i.categoryId === ds.id) i.categoryId = null; });
      if (state.filterCat === ds.id) state.filterCat = null;
      save(); closeSheet(); render(); break;
    }
    case 'export': openExport(); break;
    case 'copy-export': navigator.clipboard?.writeText($('#exportText').value); showToast('已复制'); break;
    case 'import': openImport(); break;
    case 'do-import': {
      try {
        const data = JSON.parse($('#importText').value);
        if (!Array.isArray(data.items)) throw new Error('格式不正确');
        state.items = data.items; state.cats = data.cats || defaultCats; state.settings = Object.assign({}, defaultSettings, data.settings || {});
        save(); closeModal(); scheduleTimers(); render(); showToast('导入成功');
      } catch (e) { showToast('导入失败：JSON 格式不正确'); }
      break;
    }
    case 'clear-all': {
      if (!confirm('确定清空所有事项和分类？此操作不可恢复。')) return;
      state.items = []; state.cats = defaultCats.slice();
      save(); scheduleTimers(); render(); showToast('已清空数据'); break;
    }
    case 'add-lottery': openLotteryAdd(); break;
    case 'pick-lottery': addLotteryWatch(ds.id); closeSheet(); break;
    case 'remove-lottery': if (confirm('确定移除该彩种关注？')) removeLotteryWatch(ds.id); break;
    case 'toggle-lottery': {
      const w = state.lotteryWatches.find(x => x.id === ds.id); if (!w) break;
      w.enabled = !w.enabled;
      if (!w.enabled) { clearTimeout(lotteryTimers[w.id]); delete lotteryTimers[w.id]; }
      save(); render();
      if (w.enabled) checkLottery();
      break;
    }
    case 'toggle-lottery-draw': {
      const w = state.lotteryWatches.find(x => x.id === ds.id); if (!w) break;
      w.notifyOnDraw = !w.notifyOnDraw; save(); render(); break;
    }
    case 'toggle-lottery-remind': {
      const w = state.lotteryWatches.find(x => x.id === ds.id); if (!w) break;
      w.remindBeforeDraw = !w.remindBeforeDraw; save(); scheduleLotteryRemind(w); render(); break;
    }
    case 'lottery-remind-minus': case 'lottery-remind-plus': {
      const w = state.lotteryWatches.find(x => x.id === ds.id); if (!w) break;
      w.remindMinutes = Math.max(5, Math.min(180, w.remindMinutes + (action === 'lottery-remind-plus' ? 5 : -5)));
      save(); scheduleLotteryRemind(w); render(); break;
    }
    case 'lottery-history': openLotteryHistory(ds.id); break;
    case 'refresh-lottery': checkLottery(); break;
    case 'toggle-lottery-enabled': {
      state.lotterySettings.lotteryEnabled = !state.lotterySettings.lotteryEnabled;
      save(); render();
      if (state.lotterySettings.lotteryEnabled) checkLottery();
      break;
    }
    case 'toggle-lottery-autocheck': state.lotterySettings.lotteryAutoCheck = !state.lotterySettings.lotteryAutoCheck; save(); render(); break;
  }
}

document.addEventListener('click', e => {
  const actionEl = e.target.closest('[data-action]');
  if (actionEl) {
    e.stopPropagation();
    handleAction(actionEl.dataset.action, actionEl.dataset, actionEl);
    return;
  }
  const sortEl = e.target.closest('[data-sort]');
  if (sortEl) { state.sort = sortEl.dataset.sort; render(); return; }
  const tabEl = e.target.closest('[data-tab]');
  if (tabEl) { state.tab = tabEl.dataset.tab; render(); return; }
  const symEl = e.target.closest('[data-symbol]');
  if (symEl) { $$('.symbol-cell', $('#modalRoot')).forEach(x => x.classList.remove('on')); symEl.classList.add('on'); return; }
  const colEl = e.target.closest('[data-color]');
  if (colEl) { $$('.color-dot', $('#modalRoot')).forEach(x => { x.classList.remove('on'); x.innerHTML = ''; }); colEl.classList.add('on'); colEl.innerHTML = icon('check'); return; }
  const wdEl = e.target.closest('[data-weekday]');
  if (wdEl) { wdEl.classList.toggle('on'); return; }
  const rmTag = e.target.closest('[data-remove-tag]');
  if (rmTag) { state.draft.tags.splice(Number(rmTag.dataset.removeTag), 1); rmTag.closest('.tag-pill').remove(); return; }
  const cs = e.target.closest('[data-cat-symbol]');
  if (cs) { $$('[data-cat-symbol]', $('#filterRoot')).forEach(x => x.classList.remove('on')); cs.classList.add('on'); return; }
  const cc = e.target.closest('[data-cat-color]');
  if (cc) { $$('[data-cat-color]', $('#filterRoot')).forEach(x => { x.classList.remove('on'); x.innerHTML = ''; }); cc.classList.add('on'); cc.innerHTML = icon('check'); return; }
  const row = e.target.closest('[data-item-id]');
  if (row && !e.target.closest('button')) openDetail(row.dataset.itemId);
});

document.addEventListener('change', e => {
  const f = e.target.dataset.field;
  if (f === 'unit') {
    state.draft.frequency.unit = e.target.value;
    $('#weekdayWrap', $('#modalRoot')).style.display = e.target.value === 'week' ? '' : 'none';
    const unit = UNITS.find(u => u[0] === e.target.value)[1];
    $('.step-unit', $('#modalRoot')).textContent = unit;
  } else if (f === 'updateMode') {
    state.draft.updateMode = e.target.value;
    $('#modeHint', $('#modalRoot')).textContent = e.target.value === 'auto' ? '到期后自动生成记录并顺延到下一周期' : '到期后通知你，由你确认更新';
  } else if (f === 'defaultTime') {
    state.settings.defaultReminderTime = e.target.value; save(); showToast('默认提醒时间已更新');
  } else if (f === 'lotteryProxy') {
    state.lotterySettings.lotteryProxy = e.target.value.trim(); save(); showToast('代理地址已保存');
  }
});

// ---------- 启动 ----------
function init() {
  load();
  applyTheme();
  render();
  if (state.settings.autoCheckOnLaunch) checkDue();
  scheduleTimers();
  state.lotteryWatches.forEach(scheduleLotteryRemind);
  if (state.lotterySettings.lotteryAutoCheck) checkLottery();
  setInterval(checkDue, 30000);
  setInterval(() => { if (state.lotterySettings.lotteryAutoCheck) checkLottery(); }, 5 * 60000);
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) {
      checkDue();
      if (state.lotterySettings.lotteryAutoCheck) checkLottery();
    }
  });
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
}

function applyTheme() { document.body.classList.toggle('dark', !!state.settings.dark); }

init();
