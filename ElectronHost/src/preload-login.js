'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('api', {
  getAccounts: function () { return ipcRenderer.invoke('accounts:get'); },
  addAccount: function (acc) { return ipcRenderer.invoke('accounts:add', acc); },
  deleteAccount: function (index) { return ipcRenderer.invoke('accounts:delete', index); },
  login: function (username, password) {
    return ipcRenderer.invoke('login:do', { username: username, password: password });
  },
  windowCount: function () { return ipcRenderer.invoke('windows:count'); },
  flashStatus: function () { return ipcRenderer.invoke('flash:status'); },
  onWindowsChanged: function (cb) {
    ipcRenderer.on('windows:changed', function (e, n) { cb(n); });
  }
});
