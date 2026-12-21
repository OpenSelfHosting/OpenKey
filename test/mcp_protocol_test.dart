import 'package:flutter_test/flutter_test.dart';
import 'package:openkey/src/features/bridge/mcp_protocol.dart';
import 'package:openkey/src/features/secrets/domain/entities/dev_secret.dart';

void main() {
  group('mcpIsMcpType', () {
    test('accepts MCP message types only', () {
      expect(mcpIsMcpType('mcpListSecrets'), isTrue);
      expect(mcpIsMcpType('listSecrets'), isFalse);
      expect(mcpIsMcpType(null), isFalse);
    });
  });

  group('mcpSecretMetadata', () {
    test('omits secret values', () {
      const secret = DevSecret(
        uuid: 'abc',
        name: 'GITHUB_TOKEN',
        secret: 'ghp_super_secret',
        passphrase: 'hidden',
        notes: 'do not leak',
        device: 'laptop',
      );
      final json = mcpSecretMetadata(secret);
      expect(json['name'], 'GITHUB_TOKEN');
      expect(json['hasValue'], isTrue);
      expect(json.containsKey('secret'), isFalse);
      expect(json.containsKey('passphrase'), isFalse);
      expect(json.containsKey('notes'), isFalse);
      expect(json.values.join(), isNot(contains('ghp_super_secret')));
    });
  });

  group('mcpIsAllowedEnvPath', () {
    test('allows absolute dotenv paths', () {
      expect(mcpIsAllowedEnvPath('/tmp/project/.env'), isTrue);
      expect(mcpIsAllowedEnvPath('/tmp/project/.env.local'), isTrue);
      expect(mcpIsAllowedEnvPath('/tmp/project/app.env'), isTrue);
    });

    test('rejects relative paths and non-env files', () {
      expect(mcpIsAllowedEnvPath('.env'), isFalse);
      expect(mcpIsAllowedEnvPath('/tmp/project/secrets.txt'), isFalse);
      expect(mcpIsAllowedEnvPath('/tmp/project/../.env'), isFalse);
    });
  });

  group('mcpRenderEnvFile', () {
    test('writes names and values for dotenv use, skipping SSH keys', () {
      final rendered = mcpRenderEnvFile(const [
        DevSecret(
          uuid: '1',
          name: 'GITHUB_TOKEN',
          secret: 'ghp_abc',
        ),
        DevSecret(
          uuid: '2',
          name: 'id_ed25519',
          kind: SecretKind.sshKey,
          secret: 'PRIVATE KEY',
        ),
        DevSecret(
          uuid: '3',
          name: 'local env',
          kind: SecretKind.envSnippet,
          secret: 'DATABASE_URL=postgres://localhost/db\n# comment\n',
        ),
      ]);
      expect(rendered.variableNames, ['DATABASE_URL', 'GITHUB_TOKEN']);
      expect(rendered.contents, contains('GITHUB_TOKEN=ghp_abc'));
      expect(rendered.contents, contains('DATABASE_URL=postgres://localhost/db'));
      expect(rendered.contents, isNot(contains('PRIVATE KEY')));
      expect(rendered.skippedNames, contains('id_ed25519'));
    });
  });

  group('mcpWithoutSecretValues', () {
    test('strips nested secret fields', () {
      final cleaned = mcpWithoutSecretValues({
        'ok': true,
        'secret': 'nope',
        'secrets': [
          {'name': 'A', 'value': 'hidden'},
        ],
      });
      expect(cleaned.containsKey('secret'), isFalse);
      expect((cleaned['secrets'] as List).first, {'name': 'A'});
    });
  });
}
