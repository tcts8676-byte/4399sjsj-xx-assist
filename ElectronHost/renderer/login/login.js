'use strict';

(function () {
  const api = window.api;

  let accounts = [];
  let selectedIndex = null;
  let loggingIn = false;
  let pendingDelete = -1;

  const $ = function (id) { return document.getElementById(id); };
  const listEl = $('accountList');
  const userField = $('userField');
  const passField = $('passField');
  const loginBtn = $('loginBtn');
  const messageEl = $('message');
  const countEl = $('windowCount');

  function setMessage(text, cls) {
    messageEl.textContent = text;
    messageEl.className = 'message' + (cls ? ' ' + cls : '');
  }

  function updateCount(n) {
    if (n > 0) {
      countEl.textContent = '已打开 ' + n + ' 个游戏窗口 · 点击左侧其他账号继续多开';
    } else {
      countEl.textContent = '';
    }
  }

  function renderList() {
    listEl.innerHTML = '';
    if (!accounts.length) {
      const empty = document.createElement('div');
      empty.className = 'empty';
      empty.textContent = '暂无账号\n点击下方「添加账号」';
      empty.style.whiteSpace = 'pre-line';
      listEl.appendChild(empty);
      return;
    }
    accounts.forEach(function (acc, idx) {
      const row = document.createElement('div');
      row.className = 'account-row' + (selectedIndex === idx ? ' selected' : '');

      const name = document.createElement('div');
      name.className = 'name';
      name.textContent = acc.Note ? acc.Note : acc.Username;
      row.appendChild(name);

      if (acc.Note) {
        const sub = document.createElement('div');
        sub.className = 'sub';
        sub.textContent = acc.Username;
        row.appendChild(sub);
      }

      const del = document.createElement('button');
      del.className = 'del';
      del.textContent = '✕';
      del.title = '删除此账号';
      del.addEventListener('click', function (e) {
        e.stopPropagation();
        askDelete(idx);
      });
      row.appendChild(del);

      row.addEventListener('click', function () {
        selectedIndex = idx;
        userField.value = acc.Username;
        passField.value = acc.Password;
        renderList();
        doLogin(acc.Username, acc.Password);
      });

      listEl.appendChild(row);
    });
  }

  async function refreshAccounts() {
    accounts = await api.getAccounts();
    renderList();
  }

  // --- login -----------------------------------------------------------------

  async function doLogin(username, password) {
    if (loggingIn) return;
    username = String(username || '').trim();
    password = String(password || '');
    if (!username) { setMessage('请输入账号', 'err'); return; }
    if (!password) { setMessage('请输入密码', 'err'); return; }

    if (selectedIndex === null) {
      const idx = accounts.findIndex(function (a) { return a.Username === username; });
      if (idx >= 0) { selectedIndex = idx; renderList(); }
    }

    loggingIn = true;
    loginBtn.disabled = true;
    loginBtn.style.opacity = '0.6';
    setMessage('正在登录 ' + username + ' ...');

    try {
      const result = await api.login(username, password);
      if (result.ok) {
        setMessage('登录成功：' + username + '，正在进入游戏...', 'ok');
        updateCount(result.count);
        passField.value = '';
        if (!result.flash) {
          setMessage('登录成功，但未检测到 Flash 插件（pepflashplayer.plugin），游戏将无法显示', 'warn');
        }
      } else {
        setMessage('登录失败 (' + username + '): ' + (result.error || '未知错误'), 'err');
      }
    } catch (e) {
      setMessage('登录异常: ' + (e && e.message ? e.message : String(e)), 'err');
    } finally {
      loggingIn = false;
      loginBtn.disabled = false;
      loginBtn.style.opacity = '1';
    }
  }

  // --- add / delete ---------------------------------------------------------

  function openAddModal() {
    $('modalUser').value = '';
    $('modalPass').value = '';
    $('modalNote').value = '';
    $('addModal').classList.remove('hidden');
    setTimeout(function () { $('modalUser').focus(); }, 30);
  }

  async function saveModalAccount() {
    const u = $('modalUser').value.trim();
    const p = $('modalPass').value;
    const n = $('modalNote').value.trim();
    if (!u) { setMessage('账号不能为空', 'err'); return; }
    if (!p) { setMessage('密码不能为空', 'err'); return; }
    accounts = await api.addAccount({ username: u, password: p, note: n });
    $('addModal').classList.add('hidden');
    renderList();
    setMessage('已保存账号，共 ' + accounts.length + ' 个', 'ok');
  }

  function askDelete(idx) {
    pendingDelete = idx;
    const acc = accounts[idx];
    $('confirmText').textContent = '确定删除 ' + (acc.Note || acc.Username) + ' 吗？';
    $('confirmModal').classList.remove('hidden');
  }

  async function confirmDelete() {
    if (pendingDelete >= 0) {
      accounts = await api.deleteAccount(pendingDelete);
      if (selectedIndex === pendingDelete) selectedIndex = null;
      else if (selectedIndex !== null && selectedIndex > pendingDelete) selectedIndex -= 1;
      pendingDelete = -1;
      renderList();
    }
    $('confirmModal').classList.add('hidden');
  }

  // --- wiring ----------------------------------------------------------------

  loginBtn.addEventListener('click', function () {
    doLogin(userField.value, passField.value);
  });

  passField.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') doLogin(userField.value, passField.value);
  });

  userField.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') doLogin(userField.value, passField.value);
  });

  userField.addEventListener('input', function () {
    selectedIndex = null;
    renderList();
  });

  $('addBtn').addEventListener('click', openAddModal);
  $('modalSave').addEventListener('click', saveModalAccount);
  $('modalCancel').addEventListener('click', function () {
    $('addModal').classList.add('hidden');
  });
  $('modalUser').addEventListener('keydown', function (e) { if (e.key === 'Enter') saveModalAccount(); });
  $('modalPass').addEventListener('keydown', function (e) { if (e.key === 'Enter') saveModalAccount(); });
  $('modalNote').addEventListener('keydown', function (e) { if (e.key === 'Enter') saveModalAccount(); });

  $('confirmYes').addEventListener('click', confirmDelete);
  $('confirmNo').addEventListener('click', function () {
    pendingDelete = -1;
    $('confirmModal').classList.add('hidden');
  });

  api.onWindowsChanged(updateCount);

  (async function init() {
    await refreshAccounts();
    const count = await api.windowCount();
    updateCount(count);
    const st = await api.flashStatus();
    if (!st.path) {
      setMessage('未检测到 Flash 插件：请将 pepflashplayer.plugin 放入 resources/flash/ 后重启', 'warn');
    }
  })();
})();
