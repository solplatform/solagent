# Yandex Cloud: SSH-сервер для SolAgent (настройка и грабли)

Практические заметки по тестовому серверу в Yandex Cloud (Ubuntu, OpenSSH 10.2),
на котором проверялся SSH-модуль и bootstrap ключа по паролю (в т.ч. с Android).
Многое из этого — «грабли», на которые мы уже наступали.

## 1. VM может быть остановлена (дешёвый тариф / авто-стоп / баланс)

**Симптом в приложении:** `Не удалось установить ключ` →
`SocketException: Connection timed out (OS Error: Connection timed out, errno = 110),
address = 153.51.177.106, port = 45462`.

- **Порт `45462` — это не порт сервера!** Это локальный эфемерный порт телефона:
  Dart VM (`sdk/lib/_internal/vm/bin/socket_patch.dart`, `reportError` → `localPort`)
  подставляет его в текст `SocketException`. Реальный целевой порт — `22`
  (в логе `[Bootstrap] _installKeyViaPassword START ... port=22`).
  В текущем коде сообщение показывает явный `host:22` и вырезает `, port = N`.
- Если порт 22 недоступен **и с ноутбука, и с телефона** — проблема не в приложении:
  проверьте, что VM запущена в консоли Yandex Cloud, и подождите ~30–60 с после старта.

```bash
# с ноутбука
nc -w 5 -v 153.51.177.106 22 </dev/null   # ожидаем "SSH-2.0-OpenSSH..." / succeeded
# с Android по USB
adb -s <serial> shell 'nc -w 5 153.51.177.106 22 </dev/null; echo rc=$?'
```

`ping` может не проходить (ICMP часто фильтруется) — ориентируйтесь на TCP 22.

## 2. Публичный IP и DNS после stop/start

- Если у VM **не зарезервирован** статический IP, после stop/start он может измениться.
  Проверяйте: `getent hosts sip.solplatform.pro` — A-запись должна совпадать с публичным IP VM.
  В нашем случае `153.51.177.106` сохранился, но это не гарантия.
- Хост в приложении резолвится при каждом подключении (`resolveHost`), так что после
  обновления DNS переустанавливать профиль не нужно.

## 3. Security Group и firewall на VM

- В Yandex Cloud у VM должна быть **Security Group**, разрешающая ingress TCP 22
  (для `0.0.0.0/0` или для IP клиента). Egress по умолчанию разрешён.
- На самой VM: `sudo ufw status`; если ufw включён — `sudo ufw allow 22/tcp`.
- Если `nc` снаружи не видит `SSH-2.0-...` — сначала смотрите сюда и в статус VM,
  а не в приложение.

## 4. OpenSSH 10.2 (Ubuntu): нет метода `password`, есть `keyboard-interactive`

Типичная картина на свежей Ubuntu в Yandex Cloud: в `/etc/ssh/sshd_config.d/*.conf`
(cloud-init) стоит `PasswordAuthentication no`, зато работает PAM-запрос через
`keyboard-interactive`. Проверка методов без пароля:

```bash
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  user@host true 2>&1 | grep 'that can continue'
# пример вывода: Authentications that can continue: publickey,keyboard-interactive
```

- SolAgent это поддерживает: в `SshBootstrapService` и `SshClientService.connectWithPassword`
  заданы **оба** колбэка dartssh2 — `onPasswordRequest` и `onUserInfoRequest`
  (второй отвечает паролем на PAM-промпт `keyboard-interactive`).
  С одним `onPasswordRequest` dartssh2 получает `SSHAuthFailError(All authentication methods failed)`.
- Менять sshd не обязательно. Если нужен классический `password`:
  `PasswordAuthentication yes` в `/etc/ssh/sshd_config.d/...` и `sudo systemctl reload ssh`.
- Если отключены оба метода (`AuthenticationMethods publickey`, `KbdInteractiveAuthentication no`) —
  bootstrap по паролю невозможен, используйте ручной путь (см. `docs/README.md`).
- Bootstrap не использует `sshpass`/`ssh`/`sh` на устройстве — всё на dartssh2 (pure Dart),
  поэтому работает на Android без установки чего-либо на телефон.

## 5. После переустановки/пересоздания VM меняется host key

- Приложение хранит fingerprint в `HostKeyStore`; при bootstrap и в `SshClientService.connect`
  изменившийся fingerprint логируется и обновляется автоматически.
- Системный `~/.ssh/known_hosts` bootstrap не трогает (проверка ключа идёт через `HostKeyStore`).

## 6. Чеклист быстрой диагностики

```bash
# 1) DNS и доступность TCP 22 (ноутбук)
getent hosts <host>
nc -w 5 -v <ip> 22 </dev/null

# 2) С телефона (Android по USB)
adb -s <serial> shell 'nc -w 5 <ip> 22 </dev/null; echo rc=$?'

# 3) Методы аутентификации сервера
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null user@host true 2>&1 \
  | grep 'that can continue'

# 4) Логи bootstrap в приложении
adb -s <serial> logcat -d | grep 'flutter : \[Bootstrap\]'
# ищем: _installKeyViaPassword START ... port=22, password auth OK,
#        remote install exitCode=0, key install SUCCESS

# 5) Проверка ключа на сервере
grep 'solagent@' ~/.ssh/authorized_keys   # comment = solagent@<deviceId>, права 600
ls -ld ~/.ssh                              # права 700
```

## 7. Что уже настроено и работает

- Bootstrap по паролю: dartssh2 подключается по `password`/`keyboard-interactive`,
  выполняет идемпотентную установку ключа в `~/.ssh/authorized_keys` (без `sshpass`),
  затем проверяет вход по ключу.
- Введённый пароль не теряется в течение сеанса (in-memory `SshSessionPasswordCache`),
  кнопка «Повторить» реально повторяет попытку.
- Android-сборка проверена на `moto g 9 play` (Android 11 / API 30).
