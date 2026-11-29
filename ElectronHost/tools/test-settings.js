'use strict';

const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const EventEmitter = require('events');
const { createSettingsStore } = require('../src/settings-store');
const sessionBridge = require('../src/game-session-bridge');
const swfProxy = require('../src/swf-proxy');

async function run() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'maiyatang-settings-test-'));
  const safeStorage = {
    isEncryptionAvailable: function () { return true; },
    encryptString: function (value) { return Buffer.from('test:' + value); },
    decryptString: function (value) { return value.toString('utf8').slice(5); }
  };
  let modelServer = null;
  let proxyStarted = false;

  try {
    const defaultPath = path.join(root, 'program', 'data', 'vector-db');
    const store = createSettingsStore(root, safeStorage, { defaultVectorStorePath: defaultPath });
    assert.strictEqual(store.getPublic().answerer.vectorStorePath, defaultPath,
      'vector store should default under program data directory');
    const result = store.save({
      theme: 'fresh',
      answerer: { aiAssist: true, vectorStorePath: '' },
      agents: { pk: true, quiz: true, dungeon: false },
      activeModelId: 'deepseek-1',
      models: [
        { id: 'deepseek-1', name: 'DeepSeek', provider: 'deepseek',
          baseUrl: 'https://api.deepseek.com/v1', model: 'deepseek-chat', apiKey: 'secret-test-key' },
        { id: 'bad-url', name: 'Rejected', baseUrl: 'file:///etc/passwd', model: 'bad' }
      ]
    });
    assert.strictEqual(result.theme, 'fresh');
    assert.strictEqual(result.answerer.aiAssist, true);
    assert.strictEqual(result.answerer.vectorStorePath, defaultPath);
    assert.strictEqual(result.models.length, 1, 'invalid model URL should be rejected');
    assert.strictEqual(result.models[0].hasApiKey, true);
    assert.strictEqual(Object.prototype.hasOwnProperty.call(result.models[0], 'apiKey'), false,
      'renderer must not receive the API key');

    const disk = fs.readFileSync(path.join(root, 'settings.json'), 'utf8');
    assert.ok(disk.indexOf('apiKeyEncrypted') >= 0);
    assert.strictEqual(disk.indexOf('secret-test-key'), -1, 'API key must be encrypted when encryption is available');
    assert.strictEqual(store.getRuntimeModel().model, 'deepseek-chat');

    if (process.platform === 'win32') {
      const dpapiStore = createSettingsStore(path.join(root, 'dpapi'), null);
      const dpapiResult = dpapiStore.save({
        models: [{ id: 'win-key', name: 'Windows protected', baseUrl: 'https://api.example.com/v1',
          model: 'example-chat', apiKey: 'dpapi-test-key' }],
        activeModelId: 'win-key'
      });
      const dpapiDisk = fs.readFileSync(path.join(root, 'dpapi', 'settings.json'), 'utf8');
      assert.ok(dpapiDisk.indexOf('dpapi:') >= 0);
      assert.strictEqual(dpapiDisk.indexOf('dpapi-test-key'), -1);
      assert.strictEqual(dpapiResult.models[0].hasApiKey, true);
    }

    let sessionCode = 0;
    let sessionBody = '';
    const sessionRes = {
      writableEnded: false,
      destroyed: false,
      writeHead: function (code) { sessionCode = code; },
      end: function (body) { sessionBody = body.toString(); this.writableEnded = true; }
    };
    assert.strictEqual(sessionBridge.handle({ method: 'GET' }, sessionRes, sessionBridge.ROUTE, {
      port: 43821,
      getSettings: store.getPublic,
      getModel: store.getRuntimeModel
    }), true);
    const session = JSON.parse(sessionBody);
    assert.strictEqual(sessionCode, 200);
    assert.strictEqual(session.port, 43821);
    assert.strictEqual(session.agents.pk, true);
    assert.strictEqual(JSON.stringify(session).indexOf('secret-test-key'), -1);

    let receivedAuthorization = '';
    modelServer = http.createServer(function (req, res) {
      receivedAuthorization = req.headers.authorization || '';
      let body = '';
      req.on('data', function (chunk) { body += chunk.toString(); });
      req.on('end', function () {
        const parsed = JSON.parse(body);
        assert.strictEqual(parsed.messages[0].role, 'system');
        res.writeHead(200, { 'content-type': 'application/json' });
        res.end(JSON.stringify({ choices: [{ message: { content: 'PK 建议：观察对方技能后再反击。' } }] }));
      });
    });
    await new Promise(function (resolve) { modelServer.listen(0, '127.0.0.1', resolve); });
    const modelStore = createSettingsStore(path.join(root, 'agent'), safeStorage);
    modelStore.save({
      agents: { pk: true },
      activeModelId: 'local-model',
      models: [{
        id: 'local-model',
        name: 'Local test',
        baseUrl: 'http://127.0.0.1:' + modelServer.address().port + '/v1',
        model: 'test-chat',
        apiKey: 'local-test-key'
      }]
    });
    const request = new EventEmitter();
    request.method = 'POST';
    request.headers = { origin: 'http://sjsj-client.wanwan4399.com' };
    const chatResponse = new EventEmitter();
    chatResponse.writableEnded = false;
    chatResponse.destroyed = false;
    let chatCode = 0;
    let chatBody = '';
    chatResponse.writeHead = function (code) { chatCode = code; };
    chatResponse.end = function (body) {
      chatBody = body.toString();
      chatResponse.writableEnded = true;
      chatResponse.emit('done');
    };
    const chatDone = new Promise(function (resolve) { chatResponse.once('done', resolve); });
    sessionBridge.handle(request, chatResponse, sessionBridge.CHAT_ROUTE, {
      port: 43821,
      getSettings: modelStore.getPublic,
      getModel: modelStore.getRuntimeModel
    });
    request.emit('data', Buffer.from(JSON.stringify({ agent: 'pk', prompt: '对手一直远程攻击，怎么应对？' })));
    request.emit('end');
    await chatDone;
    const chat = JSON.parse(chatBody);
    assert.strictEqual(chatCode, 200);
    assert.strictEqual(chat.ok, true);
    assert.ok(chat.answer.indexOf('观察对方') >= 0);
    assert.strictEqual(receivedAuthorization, 'Bearer local-test-key');

    swfProxy.setSessionProviders(modelStore.getPublic, modelStore.getRuntimeModel);
    await swfProxy.start({ log: function () {} });
    proxyStarted = true;
    const dynamicPort = swfProxy.getPort();
    const proxiedSession = await new Promise(function (resolve, reject) {
      http.get({
        hostname: '127.0.0.1',
        port: dynamicPort,
        path: sessionBridge.ROUTE,
        headers: { host: 'sjsj-client.wanwan4399.com' }
      }, function (response) {
        let body = '';
        response.on('data', function (chunk) { body += chunk.toString(); });
        response.on('end', function () {
          try { resolve({ status: response.statusCode, body: JSON.parse(body) }); }
          catch (error) { reject(error); }
        });
      }).on('error', reject);
    });
    assert.strictEqual(proxiedSession.status, 200);
    assert.strictEqual(proxiedSession.body.port, dynamicPort);
    assert.strictEqual(proxiedSession.body.service, 'maiyatang-game-session');

    console.log('[settings-test] OK');
  } finally {
    if (proxyStarted) swfProxy.stop();
    if (modelServer) await new Promise(function (resolve) { modelServer.close(resolve); });
    fs.rmSync(root, { recursive: true, force: true });
  }
}

run().catch(function (error) {
  console.error(error.stack || error);
  process.exitCode = 1;
});
