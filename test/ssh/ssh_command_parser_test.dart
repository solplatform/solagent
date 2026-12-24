import 'package:flutter_test/flutter_test.dart';
import 'package:sol_agent/ssh/ssh_command_parser.dart';

void main() {
  group('SshCommandParser.parse', () {
    test('parses Yandex Cloud command: ssh -l serj 153.51.189.196', () {
      final target = SshCommandParser.parse('ssh -l serj 153.51.189.196');
      expect(target.username, 'serj');
      expect(target.host, '153.51.189.196');
      expect(target.port, 22);
      expect(target.identityFiles, isEmpty);
    });

    test('parses command embedded into console text', () {
      final target = SshCommandParser.parse(
        'Для подключения к машине с помощью SSH используйте следующую '
        'команду:\nssh -l serj 153.51.189.196',
      );
      expect(target.username, 'serj');
      expect(target.host, '153.51.189.196');
    });

    test('parses user@host, -p and -i', () {
      final target = SshCommandParser.parse(
        'ssh -p 2222 -i ~/.ssh/id_ed25519 serj@example.com',
      );
      expect(target.username, 'serj');
      expect(target.host, 'example.com');
      expect(target.port, 2222);
      expect(target.identityFiles, ['~/.ssh/id_ed25519']);
    });

    test('parses attached option values (-luser, -p2222)', () {
      final target = SshCommandParser.parse('ssh -lserj -p2222 10.0.0.1');
      expect(target.username, 'serj');
      expect(target.port, 2222);
      expect(target.host, '10.0.0.1');
    });

    test('parses host only and host:port', () {
      final target = SshCommandParser.parse('ssh 10.0.0.5');
      expect(target.username, isNull);
      expect(target.host, '10.0.0.5');
      expect(target.port, 22);

      final withPort = SshCommandParser.parse('ssh 10.0.0.5:2200');
      expect(withPort.host, '10.0.0.5');
      expect(withPort.port, 2200);
    });

    test('parses ssh:// URI', () {
      final target = SshCommandParser.parse('ssh://serj@example.com:2201');
      expect(target.username, 'serj');
      expect(target.host, 'example.com');
      expect(target.port, 2201);
    });

    test('parses -o User= / Port= / IdentityFile=', () {
      final target = SshCommandParser.parse(
        'ssh -o User=root -o Port=2022 -o IdentityFile=~/.ssh/key host.local',
      );
      expect(target.username, 'root');
      expect(target.port, 2022);
      expect(target.host, 'host.local');
      expect(target.identityFiles, ['~/.ssh/key']);
    });

    test('parses IPv6 host in brackets', () {
      final target = SshCommandParser.parse('ssh -l serj [2001:db8::1]');
      expect(target.username, 'serj');
      expect(target.host, '2001:db8::1');
      expect(target.port, 22);
    });

    test('skips boolean flags and warns about unsupported options', () {
      final target = SshCommandParser.parse(
        'ssh -4v -A -J jump.example.com -L 8080:127.0.0.1:80 -l serj host',
      );
      expect(target.username, 'serj');
      expect(target.host, 'host');
      expect(target.ignoredOptions, hasLength(2));
      expect(target.ignoredOptions.first, contains('-J'));
      expect(target.ignoredOptions.last, contains('-L'));
    });

    test('warns about trailing remote command', () {
      final target = SshCommandParser.parse("ssh serj@host 'uname -a'");
      expect(target.username, 'serj');
      expect(target.host, 'host');
      expect(target.ignoredOptions.single, contains('uname -a'));
    });
  });

  group('SshCommandParser errors', () {
    SshCommandError errorOf(String input) {
      try {
        SshCommandParser.parse(input);
      } on SshCommandParseException catch (e) {
        return e.error;
      }
      fail('expected SshCommandParseException for "$input"');
    }

    test('empty input', () {
      expect(errorOf('   '), SshCommandError.empty);
    });

    test('text without ssh command', () {
      expect(errorOf('ls -la /tmp'), SshCommandError.notSsh);
      expect(SshCommandParser.tryParse('ls -la'), isNull);
    });

    test('ssh without host', () {
      expect(errorOf('ssh -l serj'), SshCommandError.noHost);
      expect(errorOf('ssh -l serj -p 2222'), SshCommandError.noHost);
    });

    test('invalid port', () {
      expect(errorOf('ssh -p abc host'), SshCommandError.invalidPort);
      expect(errorOf('ssh -p 70000 host'), SshCommandError.invalidPort);
      expect(errorOf('ssh host:0'), SshCommandError.invalidPort);
    });

    test('option without value', () {
      expect(errorOf('ssh host -p'), SshCommandError.invalidCommand);
    });
  });
}
