// Выкладка версии IronRise в RuStore через публичный API (п. 167).
// Запускается батником «Выложить в RuStore.bat» из папки «IronRise — управление»
// владельцем с включённым российским VPN (Claude с ним не работает — готовит всё заранее).
//
// Готовит Claude: версия в app/pubspec.yaml, APK «IronRise-<версия>-*.apk» в папке
// управления, текст «Что нового» в docs/store/whats-new-<x.y.z>.txt.
// Ключ — только у владельца: %USERPROFILE%\.ironrise\rustore_key.json
//   {"keyId": "<ID ключа из RuStore Console>", "key": "<закрытый ключ base64>"}
//
// Шаги: токен → черновик версии → загрузка APK → (по «Д») отправка на модерацию.
//   node tools/rustore_publish.mjs          — выкладка с вопросами
//   node tools/rustore_publish.mjs --check  — только проверить ключ и связь
import { createSign, createPrivateKey } from 'node:crypto';
import { readFileSync, readdirSync, statSync, appendFileSync, openAsBlob, existsSync } from 'node:fs';
import { join, dirname, basename } from 'node:path';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline/promises';

const PKG = 'com.ironrise.ironrise';
const AUTH_URL = 'https://public-api.rustore.ru/public/auth/';
const API = `https://public-api.rustore.ru/public/v1/application/${PKG}`;
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT = join(homedir(), 'Desktop', 'IronRise — управление');
const KEY_FILE = join(homedir(), '.ironrise', 'rustore_key.json');
const LOG = join(OUT, 'rustore-publish.log');
const WHATS_NEW_MAX = 5000;

const check = process.argv.includes('--check');

function log(msg) {
  console.log(msg);
  try {
    appendFileSync(LOG, `${new Date().toISOString()} ${msg}\n`);
  } catch {}
}

function fail(msg) {
  log(`ОШИБКА: ${msg}`);
  process.exit(1);
}

async function ask(question) {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const a = (await rl.question(`${question} (Д/Н): `)).trim().toLowerCase();
  rl.close();
  return a === 'д' || a === 'да' || a === 'y' || a === 'yes';
}

function loadKey() {
  if (!existsSync(KEY_FILE)) fail(`нет файла ключа ${KEY_FILE}`);
  const j = JSON.parse(readFileSync(KEY_FILE, 'utf8').replace(/^﻿/, ''));
  const keyId = j.keyId ?? j.key_id ?? j.id;
  const raw = (j.privateKey ?? j.key ?? '').trim();
  if (!keyId) fail(`в ${KEY_FILE} нет "keyId" — ID ключа из RuStore Console (рядом с ключом)`);
  if (!raw) fail(`в ${KEY_FILE} нет "key" — закрытого ключа`);
  const pem = raw.includes('BEGIN')
    ? raw
    : `-----BEGIN PRIVATE KEY-----\n${raw.replace(/\s+/g, '').match(/.{1,64}/g).join('\n')}\n-----END PRIVATE KEY-----\n`;
  return { keyId: String(keyId), key: createPrivateKey(pem) };
}

// Ответы API: {code: "OK" | ..., message, body, timestamp}.
async function call(url, init, what) {
  let res;
  try {
    res = await fetch(url, init);
  } catch (e) {
    fail(
      `${what}: нет связи с RuStore (${e.cause?.code ?? e.message}). ` +
        'RuStore открывается только через российский VPN — включи его и запусти батник ещё раз.',
    );
  }
  const text = await res.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    fail(`${what}: HTTP ${res.status}, ответ не JSON: ${text.slice(0, 300)}`);
  }
  if (!res.ok || data.code !== 'OK') {
    fail(`${what}: HTTP ${res.status}, ${data.code ?? ''} ${data.message ?? text.slice(0, 300)}`);
  }
  return data.body;
}

async function token({ keyId, key }) {
  // Подпись RSA-SHA512 от keyId + timestamp (ISO 8601 с зоной).
  const timestamp = new Date().toISOString().replace('Z', '+00:00');
  const sign = createSign('SHA512');
  sign.update(keyId + timestamp);
  const signature = sign.sign(key, 'base64');
  const body = await call(
    AUTH_URL,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ keyId, timestamp, signature }),
    },
    'Авторизация',
  );
  if (!body?.jwe) fail('Авторизация: в ответе нет токена');
  return body.jwe;
}

function release() {
  const pubspec = readFileSync(join(ROOT, 'app', 'pubspec.yaml'), 'utf8');
  const version = pubspec.match(/^version:\s*(\S+)/m)?.[1];
  if (!version) fail('не нашёл version в app/pubspec.yaml');
  const name = version.split('+')[0];
  const apks = readdirSync(OUT)
    .filter((f) => f.startsWith(`IronRise-${version}-`) && f.endsWith('.apk'))
    .map((f) => join(OUT, f))
    .sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs);
  if (!apks.length) fail(`в «${OUT}» нет APK IronRise-${version}-*.apk — попроси Claude собрать`);
  const notesFile = join(ROOT, 'docs', 'store', `whats-new-${name}.txt`);
  if (!existsSync(notesFile)) fail(`нет текста «Что нового»: ${notesFile}`);
  const whatsNew = readFileSync(notesFile, 'utf8').replace(/^﻿/, '').trim();
  if (whatsNew.length > WHATS_NEW_MAX) fail(`«Что нового» длиннее ${WHATS_NEW_MAX} символов`);
  return { version, apk: apks[0], whatsNew };
}

async function main() {
  log(`=== RuStore ${check ? '(проверка ключа)' : ''}`);
  const key = loadKey();
  if (check) {
    await token(key);
    log('Ключ работает, связь с RuStore есть.');
    return;
  }
  const r = release();
  const mb = (statSync(r.apk).size / 1048576).toFixed(1);
  console.log(`\nВерсия:  ${r.version}\nAPK:     ${basename(r.apk)} (${mb} МБ)\n\nЧто нового:\n${r.whatsNew}\n`);
  if (!(await ask('Создать черновик в RuStore и загрузить этот APK?'))) return log('Отменено.');

  const jwe = await token(key);
  log('Токен получен.');
  const auto = await ask('После модерации опубликовать сразу? (Н — опубликуешь сам кнопкой в консоли)');
  const versionId = await call(
    `${API}/version`,
    {
      method: 'POST',
      headers: { 'Public-Token': jwe, 'Content-Type': 'application/json' },
      body: JSON.stringify({ whatsNew: r.whatsNew, publishType: auto ? 'INSTANTLY' : 'MANUAL' }),
    },
    'Создание черновика (если черновик уже есть — удали его в RuStore Console)',
  );
  log(`Черновик создан, versionId ${versionId}.`);

  const form = new FormData();
  form.append('file', await openAsBlob(r.apk), basename(r.apk));
  log('Загружаю APK…');
  await call(
    `${API}/version/${versionId}/apk?isMainApk=true&servicesType=Unknown`,
    { method: 'POST', headers: { 'Public-Token': jwe }, body: form },
    'Загрузка APK',
  );
  log('APK загружен.');

  if (!(await ask('Отправить версию на модерацию?'))) {
    return log('Версия осталась черновиком — отправить можно в RuStore Console.');
  }
  await call(
    `${API}/version/${versionId}/commit`,
    { method: 'POST', headers: { 'Public-Token': jwe } },
    'Отправка на модерацию',
  );
  log(`Версия ${r.version} отправлена на модерацию.`);
}

main().catch((e) => fail(e.stack ?? String(e)));
