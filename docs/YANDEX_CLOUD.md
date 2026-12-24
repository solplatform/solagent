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

### Если на сервере нет пароля (вход только по ключу)

Бывает, что на свежей VM пользователь заходит только по SSH-ключу с ноутбука
(пароль не задан). Тогда парольный bootstrap не сработает — но приложение умеет
использовать **локальные ключи** с машины (`~/.ssh/id_ed25519`, `id_ecdsa`,
`id_rsa`, а также остальные `~/.ssh/id_*` без `.pub`; только desktop —
Linux/macOS/Windows):

1. В диалоге «Добавить сервер» / «Переустановить ключ» **оставьте поле пароля
   пустым** (или введите неверный пароль — при `bootstrapAuthFailed` будет
   fallback).
2. Bootstrap подключится локальным ключом (как обычный `ssh`), идемпотентно
   допишет публичный ключ приложения в `~/.ssh/authorized_keys` и проверит вход
   по новому ключу.

В `debug.log` это видно как `[LocalSshKeys] loaded ...`,
`[Bootstrap] Step 1b: install public key via local SSH keys`, затем
`[Bootstrap] key install (local key) SUCCESS`.

> В приложении есть кнопка-справка **ⓘ** (у поля пароля и в диалоге ошибки
> bootstrap) — локализованный текст (RU/EN) со всеми причинами и командами
> исправления (заблокированный пароль, отсутствие пользователя, PAM и т.д.).

На Android/iOS локальных `~/.ssh` нет — там нужен либо пароль, либо ручной путь
(добавить публичный ключ в `authorized_keys`).

### Если `SSHAuthFailError(All authentication methods failed)` на свежем сервере

Это сообщение означает: TCP/SSH-соединение установлено, dartssh2 попробовал
`password` (OpenSSH 10.2 его не предлагает), затем `keyboard-interactive`
(сервер прислал PAM-промпт `Password: `), отправил введённый пароль — и сервер
его **отклонил**. Приложение тут ни при чём: отклонены учётные данные.

Что проверить:

0. **Пароль пользователя может быть заблокирован (частый случай на свежей VM).**
   Cloud-init создаёт пользователя с `lock_passwd: true` — в `/etc/shadow` хэш с префиксом `!`,
   `passwd -S <user>` показывает статус `L`. При этом PAM отклоняет **любой** пароль:
   в `/var/log/auth.log` будет `pam_unix(sshd:auth): authentication failure ... user=<user>`
   и **ни одного** `Accepted keyboard-interactive/pam` (все успешные входы — только
   `Accepted publickey`). Приложение тут ни при чём.
   ```bash
   sudo passwd -S <user>    # P = пароль активен, L = заблокирован, NP = не задан
   sudo passwd -u <user>    # разблокировать, пароль остаётся прежним
   sudo passwd <user>       # или задать пароль заново (тоже снимает блокировку)
   ```

   > **Почему «на Linux в приложении работает, а на телефоне нет».** На desktop
   > bootstrap сначала тоже получает отказ по паролю (`bootstrapAuthFailed`), но затем
   > срабатывает fallback на локальные ключи `~/.ssh/id_*` (шаг 1b) — и ключ
   > устанавливается (`Accepted publickey` вместо `keyboard-interactive`). На Android/iOS
   > локальных `~/.ssh` нет, поэтому ошибка пароля видна как есть. Если на Linux «работает»,
   > это не значит, что пароль принят сервером — проверьте `passwd -S <user>` и `auth.log`.

1. **Логин и пароль.** На свежей VM Yandex Cloud пользователь может называться
   `ubuntu`/`yc-user`, а не `serj`. В консоли Yandex Cloud:
   ```bash
   id <user>                       # пользователь существует?
   sudo passwd <user>              # задать/сменить пароль (если не задан)
   sudo sshd -T | grep -Ei 'passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication'
   ```
   Должно быть `passwordauthentication yes` или `kbdinteractiveauthentication yes`
   (см. drop-in `99-solagent.conf` в §8.2).
2. **Проверка с ноутбука** (интерактивный ввод пароля):
   ```bash
   ssh-keygen -f "$HOME/.ssh/known_hosts" -R 'sip.solplatform.pro'   # если переустанавливали VM
   ssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive \
     <user>@sip.solplatform.pro true
   ```
   Если не пускает — проблема в учётной записи/PAM, приложение не поможет.
3. **Логи приложения.** В `debug.log` теперь видно, какие методы пробуются:
   `[Bootstrap-SSH] _currentAuthMethod = SSHAuthMethod.password`,
   `... SSHAuthMethod.keyboardInteractive`, `... SSHAuthMethod.none` и
   `[Bootstrap] Host key ... fingerprint=...`.
4. **Host key в консоли.** После переустановки VM сменился и host key: для
   системного `ssh` удалите старую запись (`ssh-keygen -f "$HOME/.ssh/known_hosts"
   -R 'sip.solplatform.pro'`). Приложению это не нужно — оно проверяет host key
   через `HostKeyStore` и автоматически обновляет fingerprint при bootstrap.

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

## 8. Подготовка сервера: пароль, sshd, known_hosts, копирование ключа (обезличенно)

Команды ниже выполняются **на самой VM** (через консоль Yandex Cloud или уже
существующий SSH-доступ). Замените `<user>` на своего пользователя,
`<server-host>` / `<server-ip>` — на хост/IP сервера.

### 8.1. Задать пароль пользователю

```bash
sudo passwd <user>
```

Нужно, если пароль ещё не задан или забыт — без него bootstrap по паролю в приложении
не сможет подключиться.

### 8.2. Включить вход по паролю / keyboard-interactive / ключу

```bash
sudo sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#*KbdInteractiveAuthentication.*/KbdInteractiveAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config

sudo systemctl restart ssh

# Проверка, что значения сохранились (должно быть yes)
sudo grep -E 'PasswordAuthentication|KbdInteractiveAuthentication|PubkeyAuthentication' /etc/ssh/sshd_config
```

> **Важно для Ubuntu / Yandex Cloud:** в `sshd_config` обычно есть
> `Include /etc/ssh/sshd_config.d/*.conf`, и drop-in'ы читаются **раньше** основного
> файла (побеждает первое встреченное значение). Cloud-init может положить туда
> `50-cloud-init.conf` с `PasswordAuthentication no`, из-за чего правка
> `/etc/ssh/sshd_config` не даст эффекта. Надёжнее создать свой drop-in и проверить
> итоговую конфигурацию:

```bash
sudo tee /etc/ssh/sshd_config.d/99-solagent.conf >/dev/null <<'EOF'
PasswordAuthentication yes
KbdInteractiveAuthentication yes
PubkeyAuthentication yes
EOF

# Сначала проверить синтаксис, потом перезапускать (чтобы не остаться без SSH)
sudo sshd -t && sudo systemctl restart ssh

# Фактически действующие значения:
sudo sshd -T | grep -E 'passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication'
```

> **Безопасность:** `PasswordAuthentication yes` открывает вход по паролю для перебора.
> После установки ключей и настройки NOPASSWD лучше вернуть `PasswordAuthentication no`
> (или ограничить доступ Security Group / fail2ban). Приложению для bootstrap
> достаточно `keyboard-interactive` (PAM) — оно умеет и его.

### 8.3. Убрать старый known_hosts (если VM переустановлена / сменился host key)

```bash
ssh-keygen -f "$HOME/.ssh/known_hosts" -R '<server-host>'
```

`$HOME` обязательно в двойных кавычках (в одинарных он не раскроется — см. «Грабли и уроки»
в `docs/README.md`). Приложению это не нужно: оно проверяет host key через `HostKeyStore`.

### 8.4. Скопировать публичный ключ с ноутбука (ручной путь)

```bash
ssh-copy-id <user>@<server-host>
```

Это ручной сценарий **с вашей машины**: `ssh-copy-id` берёт локальный `~/.ssh/id_*.pub`
(это его штатное поведение). В самом приложении `ssh-copy-id` **не используется** —
оно устанавливает сгенерированный им ключ через dartssh2 и удалённую команду,
потому что `ssh-copy-id` не читает stdin и прислал бы не тот ключ.

### 8.5. Проверка после настройки

```bash
# С ноутбука/телефона: доступен ли SSH
nc -w 5 -v <server-ip> 22 </dev/null

# С ноутбука: какие методы предлагает сервер (без ввода пароля)
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  <user>@<server-host> true 2>&1 | grep 'that can continue'

# Вход по паролю с ноутбука (должен пустить)
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null <user>@<server-host> 'whoami'

# Установленные ключи на сервере
grep 'solagent@' ~/.ssh/authorized_keys
```

## 9. Вход по команде из консоли Yandex Cloud (`ssh -l serj 153.51.189.196`)

В карточке VM Yandex Cloud показывает готовую команду подключения:
`ssh -l serj 153.51.189.196`. Перепечатывать её в поля не нужно —
в диалоге «Добавить сервер» есть поле **«Команда SSH (вставить)»**:

1. «Серверы» → **+** («Добавить сервер»).
2. Вставь команду из консоли целиком (можно вместе с текстом
   «Для подключения к машине с помощью SSH используйте следующую команду:» —
   парсер сам найдёт `ssh …`). Кнопка справа от поля вставляет из буфера.
3. Парсер (`lib/ssh/ssh_command_parser.dart`) заполнит:
   - `-l <user>` / `user@host` / `-o User=` → «Имя пользователя»;
   - хост, порт (`-p`, `host:port`, `ssh://user@host:port`) → «Хост»/«Порт»;
   - `-i <file>` / `-o IdentityFile=` → путь к ключу (используется при bootstrap).
4. Пароль оставь пустым, если с этой машины `ssh -l serj …` уже работает
   (значит, есть ключ в `~/.ssh`): bootstrap возьмёт локальные ключи
   `~/.ssh/id_*` + файлы из `-i` (см. §4 «Если на сервере нет пароля»),
   идемпотентно допишет ключ SolAgent в `authorized_keys`, дальше приложение
   работает своим ключом.

Что парсер не поддерживает и пропускает с предупреждением в диалоге:
`-J` (jump host), `-L`/`-R`/`-D` (проброс портов), `-F` (свой ssh-config),
`-W`; удалённая команда после хоста игнорируется. Булевы флаги (`-4`, `-v`,
`-t`, `-A`, …) пропускаются без предупреждения.

Ограничения: на Android/iOS локального `~/.ssh` нет — там для первичного
входа нужен пароль (или ключ, добавленный на сервер вручную, см. §8.4);
`-i <file>` на телефоне сработает, только если файл реально доступен
приложению. После bootstrap SolAgent подключается только своим ключом.

