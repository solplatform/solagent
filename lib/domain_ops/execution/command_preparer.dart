/// Подготовка и проверка shell-команд перед выполнением на сервере.
class CommandPreparer {
  const CommandPreparer();

  static const _sudoCommands = <String>[
    'apt',
    'apt-get',
    'systemctl',
    'tee',
    'chmod',
    'chown',
    'useradd',
    'usermod',
    'groupadd',
    'modprobe',
    'insmod',
    'rmmod',
    'depmod',
    'mkfs',
    'fdisk',
    'parted',
    'mount',
    'umount',
    'modinfo',
    'sysctl',
    'ip',
    'ifconfig',
    'iptables',
    'nft',
    'fwupd',
    'dnf',
    'yum',
    'rpm',
    'pacman',
    'zypper',
    'apk',
    'update-alternatives',
    'losetup',
    'dd',
    'mkswap',
    'swapon',
    'swapoff',
    'docker',
    'docker-compose',
    'podman',
  ];

  /// Опасные команды, требующие подтверждения пользователя (HITL).
  bool isDangerous(String command) {
    final lower = command.toLowerCase();
    return lower.contains('write_file') ||
        lower.contains('systemctl_restart') ||
        lower.contains('systemctl stop') ||
        lower.contains('systemctl disable') ||
        lower.contains('rm -rf') ||
        lower.contains('dd if=') ||
        lower.contains('> /dev/');
  }

  /// Добавить `sudo ` к команде, если пользователь не root и команда
  /// относится к системным утилитам без явного `sudo`.
  String withSudoIfNeeded(String command, {required bool isRoot}) {
    if (isRoot) return command;
    final trimmed = command.trim();
    for (final cmd in _sudoCommands) {
      if (trimmed.startsWith('$cmd ') || trimmed == cmd) {
        if (!trimmed.startsWith('sudo ') && !trimmed.startsWith('sudo\t')) {
          return 'sudo $command';
        }
        break;
      }
    }
    return command;
  }
}
