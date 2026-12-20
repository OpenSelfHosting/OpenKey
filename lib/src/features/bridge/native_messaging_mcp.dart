part of 'native_messaging_host.dart';

mixin _NativeMessagingMcp on _NativeMessagingHostBase {
  @override
  Future<Map<String, dynamic>> handleMcpMessage(Map<String, dynamic> msg) async {
    final type = msg['type']?.toString();
    if (_metadata?.mcpEnabled != true) {
      return {
        'ok': false,
        'error':
            'MCP is disabled. Enable it in OpenKey Settings → Data → MCP.',
      };
    }
    if (type == 'mcpPing') {
      return {
        'ok': true,
        'unlocked': _session.isUnlocked,
        'mcpEnabled': true,
        'vaultGeneration': vaultGeneration,
      };
    }
    if (!_session.isUnlocked) {
      return {'ok': false, 'error': 'Vault locked'};
    }

    switch (type) {
      case 'mcpAuthenticate':
        return _mcpAuthenticate(msg);
      case 'mcpListEnvironments':
        if (!await _ensureMcpClientApproved(msg)) {
          return _mcpDenied();
        }
        return _mcpListEnvironments();
      case 'mcpCreateEnvironment':
        if (!await _ensureMcpClientApproved(msg)) {
          return _mcpDenied();
        }
        return _mcpCreateEnvironment(msg);
      case 'mcpRenameEnvironment':
        if (!await _ensureMcpClientApproved(msg)) {
          return _mcpDenied();
        }
        return _mcpRenameEnvironment(msg);
      case 'mcpListSecrets':
        return _mcpListSecrets(msg);
      case 'mcpAppendSecrets':
        return _mcpAppendSecrets(msg);
      case 'mcpCreateLocalEnvFile':
        return _mcpCreateLocalEnvFile(msg);
      case 'mcpListLocalEnvFiles':
        return _mcpListLocalEnvFiles(msg);
      default:
        return {'ok': false, 'error': 'Unknown type'};
    }
  }

  Map<String, dynamic> _mcpDenied() => {
        'ok': false,
        'error': 'MCP request denied in OpenKey',
      };

  String _mcpClientName(Map<String, dynamic> msg) {
    final name = msg['client']?.toString().trim() ?? '';
    return name.isEmpty ? 'MCP client' : name;
  }

  Future<bool> _ensureMcpClientApproved(Map<String, dynamic> msg) async {
    if (_mcpClientApproved) return true;
    final approved = await showMcpApprovalPrompt(
      McpApprovalRequest(
        kind: McpApprovalKind.connect,
        clientName: _mcpClientName(msg),
      ),
    );
    if (approved) _mcpClientApproved = true;
    return approved;
  }

  Future<bool> _ensureMcpEnvironmentApproved(
    Map<String, dynamic> msg,
    String environment,
  ) async {
    if (!await _ensureMcpClientApproved(msg)) return false;
    final key = environment.trim().toLowerCase();
    if (_mcpApprovedEnvironments.contains(key)) return true;
    final approved = await showMcpApprovalPrompt(
      McpApprovalRequest(
        kind: McpApprovalKind.environment,
        clientName: _mcpClientName(msg),
        environment: environment,
      ),
    );
    if (approved) _mcpApprovedEnvironments.add(key);
    return approved;
  }

  Future<Map<String, dynamic>> _mcpAuthenticate(Map<String, dynamic> msg) async {
    final approved = await _ensureMcpClientApproved(msg);
    if (!approved) return _mcpDenied();
    return {
      'ok': true,
      'unlocked': true,
      'mcpEnabled': true,
    };
  }

  Future<List<DevSecret>> _mcpLoadSecrets() async {
    final secrets = _secrets;
    if (secrets == null) return const [];
    final result = await secrets.getSecrets();
    return result.fold((_) => const <DevSecret>[], (items) => items);
  }

  List<String> _mcpEnvironmentNames(List<DevSecret> secrets) {
    final names = <String>{};
    for (final device in _metadata?.secretDevices ?? const <NamedGroup>[]) {
      final name = device.name.trim();
      if (name.isNotEmpty) names.add(name);
    }
    for (final secret in secrets) {
      final name = secret.device.trim();
      if (name.isNotEmpty) names.add(name);
    }
    final list = names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  Future<Map<String, dynamic>> _mcpListEnvironments() async {
    final secrets = await _mcpLoadSecrets();
    return {
      'ok': true,
      'environments': _mcpEnvironmentNames(secrets)
          .map((name) => {'name': name})
          .toList(),
    };
  }

  Future<Map<String, dynamic>> _mcpCreateEnvironment(
    Map<String, dynamic> msg,
  ) async {
    final name = msg['name']?.toString().trim() ?? '';
    if (name.isEmpty) {
      return {'ok': false, 'error': 'Environment name required'};
    }
    try {
      GetIt.instance<SecretsBloc>().add(SecretDeviceCreated(name));
    } catch (_) {
      final metadata = _metadata;
      if (metadata == null) {
        return {'ok': false, 'error': 'Environments not available'};
      }
      final exists = metadata.secretDevices.any(
        (d) => d.name.toLowerCase() == name.toLowerCase(),
      );
      if (!exists) {
        await metadata.setSecretDevices([
          ...metadata.secretDevices,
          NamedGroup(name: name, icon: NamedGroup.deviceDefaultIcon),
        ]);
      }
    }
    return {
      'ok': true,
      'environment': {'name': name},
    };
  }

  Future<Map<String, dynamic>> _mcpRenameEnvironment(
    Map<String, dynamic> msg,
  ) async {
    final from = msg['from']?.toString().trim() ?? '';
    final to = msg['to']?.toString().trim() ?? '';
    if (from.isEmpty || to.isEmpty) {
      return {'ok': false, 'error': 'Environment names required'};
    }
    if (!await _ensureMcpEnvironmentApproved(msg, from)) {
      return _mcpDenied();
    }
    try {
      GetIt.instance<SecretsBloc>().add(SecretDeviceRenamed(from: from, to: to));
    } catch (_) {
      return {'ok': false, 'error': 'Failed to rename environment'};
    }
    _mcpApprovedEnvironments.remove(from.toLowerCase());
    _mcpApprovedEnvironments.add(to.toLowerCase());
    return {
      'ok': true,
      'environment': {'name': to},
    };
  }

  Future<Map<String, dynamic>> _mcpListSecrets(Map<String, dynamic> msg) async {
    final environment = msg['environment']?.toString().trim() ?? '';
    if (environment.isEmpty) {
      return {'ok': false, 'error': 'Environment name required'};
    }
    if (!await _ensureMcpEnvironmentApproved(msg, environment)) {
      return _mcpDenied();
    }
    final secrets = await _mcpLoadSecrets();
    final matched = secrets
        .where(
          (s) => s.device.trim().toLowerCase() == environment.toLowerCase(),
        )
        .map(mcpSecretMetadata)
        .toList();
    return {
      'ok': true,
      'environment': environment,
      'secrets': matched,
    };
  }

  Future<Map<String, dynamic>> _mcpAppendSecrets(
    Map<String, dynamic> msg,
  ) async {
    final environment = msg['environment']?.toString().trim() ?? '';
    if (environment.isEmpty) {
      return {'ok': false, 'error': 'Environment name required'};
    }
    final raw = msg['secrets'];
    if (raw is! List || raw.isEmpty) {
      return {'ok': false, 'error': 'Secrets required'};
    }
    final names = <String>[];
    for (final item in raw) {
      if (item is Map) {
        final name = item['name']?.toString().trim() ?? '';
        if (name.isNotEmpty) names.add(name);
      }
    }
    if (!await _ensureMcpClientApproved(msg)) return _mcpDenied();
    final approved = _mcpApprovedEnvironments.contains(environment.toLowerCase())
        ? true
        : await showMcpApprovalPrompt(
            McpApprovalRequest(
              kind: McpApprovalKind.environment,
              clientName: _mcpClientName(msg),
              environment: environment,
              secretNames: names,
            ),
          );
    if (!approved) return _mcpDenied();
    _mcpApprovedEnvironments.add(environment.toLowerCase());

    final repo = _secrets;
    if (repo == null) {
      return {'ok': false, 'error': 'Secrets not available'};
    }

    try {
      GetIt.instance<SecretsBloc>().add(SecretDeviceCreated(environment));
    } catch (_) {}

    final existing = await _mcpLoadSecrets();
    final saved = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final name = item['name']?.toString().trim() ?? '';
      final value = item['value']?.toString() ?? item['secret']?.toString() ?? '';
      if (name.isEmpty || value.isEmpty) {
        return {'ok': false, 'error': 'Each secret needs a name and value'};
      }
      final kind = SecretKind.fromName(item['kind']?.toString());
      DevSecret? current;
      for (final secret in existing) {
        if (secret.device.trim().toLowerCase() == environment.toLowerCase() &&
            secret.name.trim().toLowerCase() == name.toLowerCase()) {
          current = secret;
          break;
        }
      }
      if (current == null) {
        final created = await repo.createSecret(
          DevSecret(
            uuid: const Uuid().v4(),
            name: name,
            kind: kind,
            secret: value,
            device: environment,
            notes: item['notes']?.toString() ?? '',
            host: item['host']?.toString() ?? '',
            username: item['username']?.toString() ?? '',
          ),
        );
        final failed = created.fold((_) => true, (secret) {
          saved.add(mcpSecretMetadata(secret));
          return false;
        });
        if (failed) {
          return {'ok': false, 'error': 'Failed to store secret'};
        }
      } else {
        final updated = await repo.updateSecret(
          current.copyWith(
            secret: value,
            kind: kind,
            notes: item['notes']?.toString() ?? current.notes,
            host: item['host']?.toString() ?? current.host,
            username: item['username']?.toString() ?? current.username,
          ),
        );
        final failed = updated.fold((_) => true, (secret) {
          saved.add(mcpSecretMetadata(secret));
          return false;
        });
        if (failed) {
          return {'ok': false, 'error': 'Failed to update secret'};
        }
      }
    }

    return {
      'ok': true,
      'environment': environment,
      'secrets': saved,
    };
  }

  Future<File> _mcpEnvRegistryFile() async {
    final dir = await openKeyDataDir();
    return File(p.join(dir.path, 'mcp-env-files.json'));
  }

  Future<List<Map<String, dynamic>>> _mcpReadEnvRegistry() async {
    try {
      final file = await _mcpEnvRegistryFile();
      if (!await file.exists()) return [];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _mcpWriteEnvRegistry(List<Map<String, dynamic>> items) async {
    final file = await _mcpEnvRegistryFile();
    await file.writeAsString(jsonEncode(items), flush: true);
    await _chmodOwnerOnly(file.path);
  }

  Future<void> _mcpEnsureGitignore(String envPath) async {
    try {
      final dir = Directory(p.dirname(envPath));
      final gitDir = Directory(p.join(dir.path, '.git'));
      if (!await gitDir.exists()) return;
      final ignore = File(p.join(dir.path, '.gitignore'));
      final base = p.basename(envPath);
      var contents = '';
      if (await ignore.exists()) {
        contents = await ignore.readAsString();
        final lines = contents.split('\n').map((l) => l.trim());
        if (lines.contains(base) || lines.contains('/$base')) return;
      }
      final prefix = contents.isEmpty || contents.endsWith('\n') ? '' : '\n';
      await ignore.writeAsString('$contents$prefix$base\n');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _mcpCreateLocalEnvFile(
    Map<String, dynamic> msg,
  ) async {
    final environment = msg['environment']?.toString().trim() ?? '';
    final path = msg['path']?.toString().trim() ?? '';
    if (environment.isEmpty) {
      return {'ok': false, 'error': 'Environment name required'};
    }
    if (!mcpIsAllowedEnvPath(path)) {
      return {
        'ok': false,
        'error': 'Path must be an absolute .env file path',
      };
    }
    if (!await _ensureMcpEnvironmentApproved(msg, environment)) {
      return _mcpDenied();
    }
    final approved = await showMcpApprovalPrompt(
      McpApprovalRequest(
        kind: McpApprovalKind.envFile,
        clientName: _mcpClientName(msg),
        environment: environment,
        path: path,
      ),
    );
    if (!approved) return _mcpDenied();

    final secrets = (await _mcpLoadSecrets())
        .where(
          (s) => s.device.trim().toLowerCase() == environment.toLowerCase(),
        )
        .toList();
    final rendered = mcpRenderEnvFile(secrets);
    try {
      final file = File(path);
      final parent = file.parent;
      if (!await parent.exists()) {
        return {'ok': false, 'error': 'Parent directory does not exist'};
      }
      await file.writeAsString(rendered.contents, flush: true);
      await _chmodOwnerOnly(file.path);
      await _mcpEnsureGitignore(path);
      final registry = await _mcpReadEnvRegistry();
      registry.removeWhere((item) => item['path'] == path);
      registry.add({
        'path': path,
        'environment': environment,
        'variables': rendered.variableNames,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await _mcpWriteEnvRegistry(registry);
      return {
        'ok': true,
        'path': path,
        'environment': environment,
        'variables': rendered.variableNames,
        'skipped': rendered.skippedNames,
      };
    } catch (e, st) {
      okDebugLog('MCP env file write failed: $e\n$st');
      return {'ok': false, 'error': 'Failed to write env file'};
    }
  }

  Future<Map<String, dynamic>> _mcpListLocalEnvFiles(
    Map<String, dynamic> msg,
  ) async {
    if (!await _ensureMcpClientApproved(msg)) return _mcpDenied();
    final environment = msg['environment']?.toString().trim() ?? '';
    if (environment.isNotEmpty &&
        !await _ensureMcpEnvironmentApproved(msg, environment)) {
      return _mcpDenied();
    }
    final registry = await _mcpReadEnvRegistry();
    final files = registry.where((item) {
      if (environment.isEmpty) return true;
      return (item['environment']?.toString() ?? '').toLowerCase() ==
          environment.toLowerCase();
    }).map((item) {
      return {
        'path': item['path'],
        'environment': item['environment'],
        'variables': item['variables'] ?? <String>[],
        'updatedAt': item['updatedAt'],
      };
    }).toList();
    return {'ok': true, 'files': files};
  }
}
